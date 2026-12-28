import QtQuick
import Quickshell
import Quickshell.Io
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
 * puts it back, sideways brings the task next to it. The desktop itself stays where it is:
 * this window covers it with the wallpaper and live pictures of the windows, at first
 * exactly in place, so nothing is seen to change hands.
 *
 * In Recents a tap goes to a card, a long press puts its window next to what is on the
 * screen, a window thrown up closes, a tap beside the cards goes home. The button under the
 * card in the middle opens the drawer to pick an app that is to stand beside its windows.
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
        onModeChanged: {
            NavGesture.onScreen = root.mode !== "idle";
            NavGesture.inFlight = root.mode === "leave" && root.shown;
            MotionLog.note("up", root.mode === "idle" ? 0 : 1);
        }
        mask: Region { item: root.mode === "open" ? touch : null }

        // ── Tasks ── one card each (services/Tasks), the newest right
        readonly property var keys: Tasks.list.map(t => t.key)
        readonly property int activeDesktop: Hyprland.monitorFor(modelData)?.activeWorkspace?.id ?? HyprlandData.activeWorkspace?.id ?? 0
        readonly property string activeKey: Tasks.on(activeDesktop)
        // the empty home desktop is right of the last card
        function slotOf(key: string): int {
            const i = root.keys.indexOf(key);
            return i >= 0 ? i : root.keys.length;
        }

        // ── Geometry ──
        readonly property real cardScale: 0.7
        // the finger's way up that makes the desktop a card
        readonly property real cardTravel: 0.3 * screenH
        readonly property real gap: 16 * Appearance.effectiveScale
        readonly property real shownLift: lift.value * catchUp
        readonly property real factor: (1 - 0.3 * Math.max(0, slide)) * (shownLift <= 1
            ? 1 - (1 - cardScale) * Math.max(-0.05, shownLift)
            : cardScale * (0.55 + 0.45 * Math.exp(-(shownLift - 1) * 1.1)))
        readonly property real centerY: {
            const card = areaH * 0.45;
            return shownLift <= 1 ? areaH / 2 + (card - areaH / 2) * shownLift : card - (shownLift - 1) * cardTravel * 0.5;
        }
        readonly property real spacing: screenW * factor + gap

        // seconds and swing (widgets/Spring) of what comes next: landing in Recents swings a
        // little, going back to the app does not, home is the longest way
        property real heavy: 0.34
        property real firm: 1
        Spring { id: lift; rest: 0.002; give: 0.03; response: root.heavy; damping: root.firm }
        Spring { id: position; rest: 0.001; give: 0.02; response: root.heavy; damping: Math.max(0.9, root.firm) }
        readonly property bool moving: lift.running || position.running
        // for tests/motion
        readonly property real cardBottom: areaTop + centerY + areaH * factor / 2
        readonly property real cardWidth: screenW * factor
        readonly property real cardX: (grabbedAt - position.value) * spacing
        onCardBottomChanged: if (mode !== "idle") MotionLog.note("card.bottom", cardBottom)
        onCardWidthChanged: if (mode !== "idle") MotionLog.note("card.width", cardWidth)
        onCardXChanged: if (mode !== "idle") MotionLog.note("card.x", cardX)
        onPresenceChanged: MotionLog.note("veil", presence)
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
            const card = cards.itemAt(root.slotOf(root.activeKey));
            return !card || card.picturesReady;
        }
        onPicturesReadyChanged: root.show(false)
        Timer { id: patience; interval: 150; onTriggered: root.show(true) }
        function show(force: bool): void {
            if (root.shown || root.mode === "idle" || !(force || root.picturesReady || root.plugin && root.fromApp)) return;
            root.shown = true;
            // under a finger the cards follow it (follow)
            if (!root.entering) catchUpAnim.restart();
            else root.slideTo(root.mode === "drag" ? root.slideTarget : 0);
        }

        // from the empty desktop the cards come in from the left, at their size
        property bool entering: false
        // The cards have weight: the finger draws them on a spring, which lags a flick,
        // swings a little past its place and settles.
        property real slideTarget: 0
        readonly property real slide: rise.value
        Spring { id: rise; rest: 0.002; give: 0.03; response: 0.45; damping: 0.75 }
        function slideTo(to: real): void {
            root.slideTarget = to;
            // unseen it does not move, or a quick swipe would find the cards already there
            if (root.shown) rise.glideTo(to);
        }
        // the way up (in screen widths) at which the cards from the home screen are all in
        readonly property real riseTravel: 0.4
        onSlideChanged: MotionLog.note("slide", slide)
        function arrive(fromHome: bool): void {
            root.entering = fromHome;
            root.slideTarget = fromHome ? 1 : 0;
            rise.jump(root.slideTarget);
            catchUpAnim.stop();
            root.catchUp = 1;
        }

        // ── The live window ──
        // With plugin/hpnav.cpp loaded, a swipe from an app moves the app's own window:
        // Hyprland draws it where the card is, and only the neighbours are pictures. The
        // picture takes its place when the cards come to rest, or the app goes elsewhere.
        property bool plugin: false
        Process {
            id: findPlugin
            running: true
            command: ["hyprctl", "plugin", "list"]
            stdout: StdioCollector { onStreamFinished: root.plugin = text.includes("hpnav") }
        }
        property bool fromApp: false
        property bool handed: false
        // by its key: its place in the list changes as soon as the swipe begins (Tasks.use), and
        // another card would be moved, with this window left lying behind its own picture
        property string liveKey: ""
        readonly property int liveSlot: root.keys.indexOf(root.liveKey)
        // on the way home: the desktop is already bare behind the flying picture
        property bool bare: false
        readonly property bool live: plugin && fromApp && !handed
            && (mode === "drag" || mode === "open" || mode === "leave" && !homing && lift.to === 0)
        // over the desktop behind the cards; on a live window Hyprland draws it (hpnav)
        readonly property real shade: 0.45 * Math.max(0, Math.min(1, root.shownLift)) * root.presence
        property string sent: ""
        function drive(): void {
            const card = cards.itemAt(root.liveSlot);
            if (!card) return;
            const at = `hl.plugin.hpnav.set("${card.windows.map(w => w.address).join(" ")}", ${card.factor.toFixed(4)}, `
                + `${card.x.toFixed(1)}, ${(root.areaTop + card.y).toFixed(1)}, ${root.areaTop}, ${root.shade.toFixed(3)})`;
            if (at === root.sent) return;
            root.sent = at;
            // hl.dispatch takes a function, not what our call returns
            Hyprland.dispatch(`function() ${at} end`);
        }
        onLiveChanged: {
            if (live) {
                handBack.stop();
                root.sent = "";
            } else {
                handBack.restart();
                if (root.bare) Hyprland.dispatch("function() hl.plugin.hpnav.undim() end");
            }
        }
        Timer {
            id: handBack
            // long enough for the picture to lie over the window, or for the window to leave
            interval: root.mode === "idle" ? 1 : 180
            onTriggered: Hyprland.dispatch("function() hl.plugin.hpnav.clear() end")
        }
        FrameAnimation {
            running: root.live && root.shown
            onTriggered: {
                root.drive();
                if (root.mode === "open" && !root.moving) root.handed = true;
            }
        }

        // ── The keyboard goes with the app ──
        // It is part of the app's card (hpnav draws it there) as long as Recents is up, so the
        // window keeps its size. Put away once the app is closed or left.
        // the apps that have the keyboard: each one's card shows it, and they open with it
        property var stowed: ({}) // key -> 1, how clear it is drawn
        property bool carrying: false // the cards are drawing it
        property string keyboardSent: ""
        // `on` is the app in front, whose keyboard is as it is now
        function noteKeyboard(on: string): void {
            if (on) {
                if (OnScreenKeyboard.visible) root.stowed[on] = 1;
                else delete root.stowed[on];
            }
            keyboardGone.stop();
            root.carrying = root.plugin && Object.keys(root.stowed).length > 0;
            root.keyboardSent = "";
        }
        // `only`: the card that stays on the screen
        function driveKeyboard(only: string): void {
            const at = [];
            for (const key of only ? [only] : Object.keys(root.stowed)) {
                const i = root.keys.indexOf(key);
                const card = i < 0 ? null : cards.itemAt(i);
                if (!card) continue;
                // not presence: the overlay fades out over an app that is already back, keyboard and all
                const alpha = root.homing ? (i === root.homeSlot ? root.homeAlpha : 1 - root.homeProgress)
                    : (lift.to > 1 ? root.presence : 1) * card.whole.shown * (card.typing?.shown ?? 1) * root.stowed[key];
                at.push(card.factor.toFixed(4), card.x.toFixed(1), (root.areaTop + card.y + card.whole.value + (card.typing?.value ?? 0)).toFixed(1), alpha.toFixed(3));
            }
            const call = at.length ? `hl.plugin.hpnav.kbd(${root.areaTop}, ${at.join(", ")})` : "";
            if (!call || call === root.keyboardSent) return;
            root.keyboardSent = call;
            Hyprland.dispatch(`function() ${call} end`);
        }
        function freeKeyboard(): void {
            Hyprland.dispatch("function() hl.plugin.hpnav.kbdclear() end");
        }
        // Recents is over: `key` is the app now in front, "" for the home screen
        function settleKeyboard(key: string): void {
            const drawn = root.carrying;
            root.carrying = false;
            if (key && root.stowed[key]) {
                if (OnScreenKeyboard.visible) root.freeKeyboard();
                else {
                    // its picture stays until the real keyboard is up, and no other one
                    root.driveKeyboard(key);
                    OnScreenKeyboard.show();
                    keyboardGone.restart();
                }
            } else if (OnScreenKeyboard.visible && drawn) {
                OnScreenKeyboard.hide();
                // hidden first: freed while still there, it would flash at its own place
                keyboardGone.restart();
            } else root.freeKeyboard();
        }
        // thrown away or closed: it has no keyboard to come back to
        function forgetKeyboard(key: string): void {
            if (!root.stowed[key]) return;
            // its picture would stay where it was drawn last
            root.stowed[key] = 0;
            if (root.carrying) root.driveKeyboard("");
            delete root.stowed[key];
            if (key === root.activeKey && OnScreenKeyboard.visible) OnScreenKeyboard.hide();
        }
        Connections {
            target: OnScreenKeyboard
            function onVisibleChanged() {
                if (OnScreenKeyboard.visible && !root.carrying && keyboardGone.running) { keyboardGone.stop(); root.freeKeyboard(); }
            }
        }
        Timer { id: keyboardGone; interval: 400; onTriggered: root.freeKeyboard() }
        FrameAnimation {
            running: root.carrying && root.shown
            onTriggered: root.driveKeyboard("")
        }

        // ── Following the finger ──
        property real liftBase: 0
        // the task of a card that was caught on its way home
        property string caught: ""
        property string leftFrom: ""
        function take(): void {
            // over Recents, or a card still on its way somewhere: it goes on from there
            const open = root.mode === "open" || root.mode === "leave" && root.shown;
            // before the flight is called off below: it is what tells which task to bring back
            root.caught = root.mode === "leave" && (root.homing || lift.to > 1) ? root.leftFrom : "";
            if (root.homing) {
                // caught on its way home: it is a card again
                root.homing = false;
                lift.jump(1);
            }
            root.liftBase = open ? lift.value : 0;
            root.mode = "drag";
            presenceAnim.stop();
            if (open && root.presence < 1) root.present(root.presence, 1);
            else root.presence = 1;
            // over Recents or a card on its way, the pictures go on
            if (open) root.handed = true;
            else {
                // it can be unloaded (a Hyprland update): ask again for the next swipe
                findPlugin.running = false;
                findPlugin.running = true;
                root.fromApp = !NavGesture.fromHome && !NavGesture.sideways && root.activeKey !== "";
                root.handed = false;
                root.bare = false;
                root.liveKey = root.activeKey;
                root.noteKeyboard(root.fromApp ? root.activeKey : "");
                // along the edge the order stands, so the next swipe goes further back
                if (!NavGesture.sideways) Tasks.use(root.activeDesktop);
                const slot = root.slotOf(root.activeKey);
                // from the home screen Recents comes in with the newest app; along the edge
                // the finger brings it itself
                const enters = NavGesture.fromHome && !NavGesture.sideways;
                position.jump(enters ? Math.max(0, slot - 1) : slot);
                lift.jump(0);
                root.arrive(enters);
                patience.restart();
                root.show(false);
            }
            root.grabbedAt = position.value;
            root.follow();
        }
        function follow(): void {
            if (root.mode !== "drag") return;
            if (root.entering) {
                lift.jump(1);
                root.slideTo(1 - Math.max(0, Math.min(1, NavGesture.up / root.riseTravel)));
            } else lift.jump(Math.max(0, root.liftBase + NavGesture.up * root.screenW / root.cardTravel));
            const at = root.grabbedAt - NavGesture.dx * root.screenW / root.spacing;
            position.jump(Math.max(-0.4, Math.min(root.keys.length - 0.6 + (NavGesture.fromHome ? 1 : 0), at)));
        }

        // ── Letting go ──
        // vx, vy: widths per second, right and up
        function settle(toLift: real, toSlot: real, vx: real, vy: real): void {
            const last = Math.max(0, root.keys.length - 1);
            root.heavy = toLift === 1 ? 0.38 : toLift === 0 ? 0.32 : 0.46;
            root.firm = toLift === 1 ? 0.82 : 1;
            lift.release(vy * root.screenW / root.cardTravel);
            lift.glideTo(toLift);
            position.release(-vx * root.screenW / root.spacing);
            position.glideTo(toLift === 1 ? Math.max(0, Math.min(last, toSlot)) : toSlot);
        }
        function leave(toLift: real, toSlot: real, vx: real, vy: real): void {
            if (toLift > 1) root.leftFrom = root.caught || root.keys[Math.round(position.value)] || "";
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
            if (root.carrying) root.settleKeyboard(!root.homing && lift.to === 0 ? root.keys[Math.round(position.to)] || "" : "");
            root.mode = "idle";
            root.shown = false;
            root.homing = false;
            root.fromApp = false;
            root.bare = false;
            root.entering = false;
            root.slideTarget = 0;
            rise.jump(0);
            patience.stop();
            lift.jump(0);
            root.presence = 1;
        }

        FrameAnimation {
            running: root.mode === "leave"
            onTriggered: {
                if (root.homing) {
                    const t = Date.now() - root.leftAt;
                    if (t >= root.switchTime && (root.homeAlpha <= 0.01 || !homeSize.running) || t > 800) root.done();
                    return;
                }
                // on the way home the card dissolves as it shrinks
                if (lift.to > 1) root.presence = Math.min(root.presence, 1 - Math.max(0, Math.min(1, lift.value - 1)));
                if (Date.now() - root.leftAt >= root.switchTime && !rise.running && (!root.moving || root.presence === 0)) root.done();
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
                const here = root.slotOf(root.activeKey);
                let to = kind === "next" ? here + 1 : kind === "prev" ? here - 1 : here;
                if (to !== here) root.handed = true;
                if (to >= 0 && to < root.keys.length && to !== here)
                    Tasks.show(root.keys[to], root.activeDesktop, null);
                else to = here;
                if (!root.shown) {
                    // over before the first picture: nothing to animate, unless the app
                    // goes home, which would otherwise just vanish
                    if (kind !== "recents" && !(kind === "home" && !NavGesture.fromHome)) { root.done(); return; }
                    root.show(true);
                }
                if (root.entering && kind !== "recents" && kind !== "next" && kind !== "prev") {
                    // not far enough: the cards go back where they came from
                    root.mode = "leave";
                    root.leftAt = Date.now();
                    root.slideTo(1);
                    return;
                }
                if (kind === "recents") {
                    if (root.entering) root.slideTo(0);
                    root.mode = "open";
                    root.settle(1, Math.round(position.value - vx * 0.15), vx, vy);
                } else if (kind === "home") {
                    if (NavGesture.fromHome) root.leave(2.2, position.value, 0, Math.max(vy, 1));
                    else root.flyHome(vy);
                } else {
                    if (kind === "cancel" && root.caught) {
                        // home was called off after all
                        to = root.slotOf(root.caught);
                        Tasks.show(root.caught, root.activeDesktop, null);
                    }
                    root.leave(0, to, vx, vy);
                }
            }
            function onRecentsOpenChanged() {
                if (NavGesture.recentsOpen && root.mode !== "open" && root.mode !== "drag") {
                    // without a finger: the corner's diagonal, SUPER+Tab
                    HyprlandData.updateWindowList();
                    Tasks.use(root.activeDesktop);
                    const slot = root.slotOf(root.activeKey);
                    const fromHome = slot >= root.keys.length;
                    root.fromApp = false;
                    root.mode = "open";
                    root.noteKeyboard(fromHome ? "" : root.activeKey);
                    if (!root.shown) {
                        lift.jump(fromHome ? 1 : 0);
                        position.jump(Math.min(slot, Math.max(0, root.keys.length - 1)));
                    }
                    root.present(fromHome ? 0 : 1, 1);
                    root.arrive(fromHome && !root.shown);
                    patience.restart();
                    root.show(false);
                    root.settle(1, position.value, 0, 0);
                } else if (!NavGesture.recentsOpen && root.mode === "open") {
                    root.closeTo(root.activeKey);
                }
            }
        }

        function closeTo(key: string): void {
            root.handed = true;
            const slot = root.slotOf(key);
            if (slot >= root.keys.length) {
                root.leave(2.2, position.value, 0, 0);
            } else {
                root.leave(0, slot, 0, 0);
            }
        }

        // ── Home ──
        // Ported from AOSP Launcher3 (RectFSpringAnim, SwipeUpAnimationLogic), Copyright
        // (C) The Android Open Source Project, Apache License 2.0: the window flies to its
        // icon on three springs of its own (x, y, size; response = 2π/√stiffness), going
        // on at the finger's speed, and fades out as it gets there.
        property bool homing: false
        property int homeSlot: -1
        property real homeFrom: 1
        readonly property real iconSize: 56 * Appearance.effectiveScale
        Spring { id: homeX; rest: 0.5; response: 0.296; damping: 0.965 }
        Spring { id: homeY; rest: 0.5; response: 0.314; damping: 0.95 }
        Spring { id: homeSize; rest: 0.002; give: 0.03; response: 0.281; damping: 0.99 }
        readonly property real homeProgress: Math.max(0, Math.min(1, homeSize.value))
        readonly property real homeFactor: homeFrom + (iconSize / screenW - homeFrom) * homeProgress
        // ACCELERATE_1_5 over progress 0..0.85
        readonly property real homeAlpha: 1 - Math.pow(Math.min(1, homeProgress / 0.85), 3)
        onHomingChanged: NavGesture.goingHome = homing
        function flyHome(vy: real): void {
            const card = cards.itemAt(Math.round(position.value));
            if (!card) { root.leave(2.2, position.value, 0, vy); return; }
            root.homeSlot = Math.round(position.value);
            root.leftFrom = root.keys[root.homeSlot];
            root.homeFrom = card.width / root.screenW;
            root.bare = root.live;
            homeX.jump(card.x + card.width / 2);
            homeY.jump(card.y + card.height / 2);
            homeSize.jump(0);
            // the finger's speed, never slower than a throw, soft above the cap (px/s)
            let speed = Math.max(650, vy * root.screenW);
            if (speed > 1650) speed = 1650 + Math.pow(speed - 1650, 1 / 1.4);
            root.homing = true;
            root.mode = "leave";
            root.leftAt = Date.now();
            presenceAnim.stop();
            homeY.release(-speed);
            homeX.glideTo(root.screenW / 2);
            homeY.glideTo(root.areaH - 48 * Appearance.effectiveScale);
            homeSize.glideTo(1);
        }

        // ── In Recents ──
        function open(card: var, window: var): void {
            root.handed = true;
            if (!card || !window) return;
            // up at once, so the app is laid out for it while the card flies, not after
            if (root.stowed[card.task] && !OnScreenKeyboard.visible) OnScreenKeyboard.show();
            Tasks.show(card.task, root.activeDesktop, window);
            root.leave(0, root.slotOf(card.task), 0, 0);
            NavGesture.recentsOpen = false;
        }
        // next to the windows of the desktop Recents was opened over
        function openBeside(card: var, window: var): void {
            root.handed = true;
            if (!card || !window) return;
            const here = root.activeKey;
            if (card.task === here || !here) { root.open(card, window); return; }
            Hyprland.dispatch(HyprlandCompat.dspMoveToWsSilent(String(root.activeDesktop), `address:${window.address}`));
            Hyprland.dispatch(HyprlandCompat.dspFocusWindow(`address:${window.address}`));
            root.leave(0, root.slotOf(here), 0, 0);
            NavGesture.recentsOpen = false;
        }
        function goHome(): void {
            root.handed = true;
            const card = cards.itemAt(Math.round(position.value));
            // the app in front flies to the dock; from the empty desktop the cards just go
            if (card && card.task === root.activeKey) root.flyHome(0);
            else root.leave(2.2, position.value, 0, 0);
            Tasks.park(root.activeDesktop);
            NavGesture.recentsOpen = false;
        }
        function close(card: var, addresses: var): void {
            if (addresses.includes(card.main?.address)) root.forgetKeyboard(card.task);
            Tasks.close(addresses);
        }
        // an app from the drawer to stand beside the windows of this card
        function addTo(card: var): void {
            if (card) AppLaunch.pick(card.task, card.name);
        }
        Connections {
            target: AppLaunch
            // picked: the card becomes the desktop, where the app is about to open
            function onChosen(task) {
                const card = cards.itemAt(root.keys.indexOf(task));
                if (root.mode !== "open" || !card) return;
                root.forgetKeyboard(task);
                root.open(card, card.main);
            }
        }
        onKeysChanged: {
            // closed some other way; an empty list is only a list not read yet
            if (root.keys.length) Object.keys(root.stowed).filter(k => root.keys.indexOf(k) < 0).forEach(root.forgetKeyboard);
            if (root.mode !== "open") return;
            position.glideTo(Math.max(0, Math.min(root.keys.length - 1, Math.round(position.to))));
            // the last card thrown away: nothing left to show
            if (root.keys.length === 0) NavGesture.recentsOpen = false;
        }

        Item {
            id: stage
            anchors.fill: parent
            opacity: root.shown ? 1 : 0
            focus: root.mode === "open"
            Keys.onEscapePressed: NavGesture.recentsOpen = false

            // on the way home the desktop itself comes up behind the flying card
            Item {
                anchors.fill: parent
                opacity: root.live || root.bare ? 0 : root.homing ? 1 - Math.min(1, root.homeProgress * 2) : root.entering ? 1 - root.slide : 1
                // the shade comes over the desktop as the picture takes over
                Behavior on opacity {
                    enabled: !root.live && !root.homing && root.mode === "open"
                    NumberAnimation { duration: 150 }
                }
                // The wallpaper as the desktop shows it (panels/Background), and a shade over it.
                // Never see-through: the app itself would show behind its own shrunk card.
                Rectangle {
                    anchors.fill: parent
                    color: "#0b0e14"
                }
                Image {
                    anchors.fill: parent
                    fillMode: Image.PreserveAspectCrop
                    sourceSize: Qt.size(Math.round(root.screenW * root.modelData.devicePixelRatio), Math.round(root.screenH * root.modelData.devicePixelRatio))
                    source: Config.ready ? Config.options.appearance.background.wallpaperPath : ""
                }
                Rectangle {
                    anchors.fill: parent
                    color: "black"
                    opacity: root.shade
                }
            }

            Item {
                y: root.areaTop
                width: root.screenW
                height: root.areaH

                Repeater {
                    id: cards
                    // keys, so that a card stays the same when the window list is read again
                    model: ScriptModel { values: root.keys }

                    RecentsCard {
                        id: card
                        required property string modelData
                        required property int index
                        // cards beside a closed one move up
                        property real slot: index
                        Behavior on slot {
                            enabled: root.mode === "open"
                            NumberAnimation { duration: 380; easing.type: Easing.BezierSpline; easing.bezierCurve: Appearance.animationCurves.expressiveDefaultSpatial }
                        }
                        readonly property real distance: Math.abs(slot - position.value)

                        task: modelData
                        windows: Tasks.windowsOf(modelData)
                        areaTop: root.areaTop
                        readonly property bool flying: root.homing && index === root.homeSlot
                        factor: flying ? root.homeFactor : root.factor
                        width: root.screenW * factor
                        height: root.areaH * factor
                        x: flying ? homeX.value - width / 2
                            : root.screenW / 2 + (slot - position.value) * root.spacing - width / 2 - root.slide * root.screenW
                        y: flying ? homeY.value - height / 2 : root.centerY - height / 2
                        visible: distance < 2 && !!modelData
                        // pictures of the cards in sight and of the next one, moving only in sight;
                        // kept while Recents is away: a parked window does not always give a new one
                        wanted: distance < 2.5
                        readonly property bool isLive: root.live && index === root.liveSlot
                        live: root.visible && distance < 1.5 && !isLive
                        settled: root.mode === "open"
                        titleOpacity: root.homing ? 0 : Math.max(0, Math.min(1, (root.shownLift - 0.6) / 0.4)) * (1 - Math.min(1, Math.max(0, root.shownLift - 1.2) * 3))
                        opacity: isLive ? 0 : flying ? root.homeAlpha
                            : root.presence * whole.shown * (root.homing ? 1 - root.homeProgress : 1)

                        onThrown: addresses => root.close(card, addresses)
                    }
                }

                StyledText {
                    anchors.centerIn: parent
                    // stays in the middle and fades in, from the empty desktop with the finger
                    opacity: Math.max(0, Math.min(1, root.entering ? 1 - root.slide : root.shownLift))
                    visible: root.keys.length === 0 && (root.mode === "open" || root.entering)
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
                    property var grip: [] // what is thrown, once the finger goes up or down
                    Speedometer { id: across }
                    Speedometer { id: along }

                    function cardAt(x: real, y: real): var {
                        for (let i = 0; i < cards.count; i++) {
                            const c = cards.itemAt(i);
                            if (c && c.visible && x >= c.x && x < c.x + c.width && y >= c.y && y < c.y + c.height) return c;
                        }
                        return null;
                    }

                    onPressed: mouse => {
                        startX = mouse.x;
                        startY = mouse.y;
                        root.handed = true;
                        across.reset(mouse.x);
                        along.reset(mouse.y);
                        axis = "";
                        grip = [];
                        card = cardAt(mouse.x, mouse.y);
                        // a finger stops the strip where it is
                        position.jump(position.value);
                        root.grabbedAt = position.value;
                    }
                    onPositionChanged: mouse => {
                        const dx = mouse.x - startX, dy = mouse.y - startY;
                        across.add(mouse.x);
                        along.add(mouse.y);
                        if (axis === "" && Math.hypot(dx, dy) > 10 * Appearance.effectiveScale) {
                            axis = Math.abs(dx) > Math.abs(dy) ? "x" : "y";
                            if (axis === "y" && card) grip = card.grip(startX - card.x, startY - card.y);
                        }
                        if (axis === "x") {
                            const at = root.grabbedAt - dx / root.spacing;
                            position.jump(Math.max(-0.4, Math.min(root.keys.length - 0.6, at)));
                        } else for (const t of grip) t?.pull(Math.min(0, dy));
                    }
                    onReleased: mouse => {
                        if (root.mode !== "open") return; // the long press has done it
                        const vx = across.speed(), vy = along.speed();
                        MotionLog.note("release", -vy);
                        if (axis === "x") {
                            root.settle(1, Math.round(position.value - 0.25 * vx / root.spacing), vx / root.screenW, 0);
                        } else {
                            root.settle(1, Math.round(position.value), 0, 0);
                            if (grip[0]) {
                                const away = vy < -600 * Appearance.effectiveScale || (vy < 200 && -grip[0].value > 0.3 * grip[0].height);
                                for (const t of grip) t?.letGo(vy, away);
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
                        for (const t of grip) t?.letGo(0, false);
                        root.settle(1, Math.round(position.value), 0, 0);
                    }
                }

                // Under the card in the middle, and only for it: it goes while the cards slide
                RippleButton {
                    id: addButton
                    readonly property real s: Appearance.effectiveScale
                    readonly property int slot: Math.round(position.value)
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: root.centerY + root.areaH * root.factor / 2 + 14 * s
                    implicitWidth: addRow.implicitWidth + 36 * s
                    implicitHeight: 44 * s
                    buttonRadius: height / 2
                    visible: opacity > 0
                    enabled: opacity > 0.5
                    opacity: closeAll.shown * Math.max(0, 1 - 3 * Math.abs(position.value - slot))
                    onClicked: root.addTo(cards.itemAt(slot))
                    Row {
                        id: addRow
                        anchors.centerIn: parent
                        spacing: 8 * addButton.s
                        MaterialSymbol {
                            anchors.verticalCenter: parent.verticalCenter
                            text: "add"
                            iconSize: 20 * addButton.s
                            color: addLabel.color
                        }
                        StyledText {
                            id: addLabel
                            anchors.verticalCenter: parent.verticalCenter
                            text: I18nService.tr("Add an app")
                            color: addButton.textColor
                        }
                    }
                }

                RippleButton {
                    id: closeAll
                    readonly property real shown: root.mode === "open" && root.keys.length > 0 ? Math.max(0, Math.min(1, root.shownLift * 2 - 1)) * root.presence : 0
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: root.areaH - height - 56 * Appearance.effectiveScale
                    implicitWidth: 128 * Appearance.effectiveScale
                    implicitHeight: 44 * Appearance.effectiveScale
                    buttonRadius: height / 2
                    buttonText: I18nService.tr("Close all")
                    visible: opacity > 0
                    opacity: shown
                    Behavior on opacity { NumberAnimation { duration: 120 } }
                    onClicked: {
                        for (let i = 0; i < cards.count; i++) {
                            const c = cards.itemAt(i);
                            if (c && !c.whole.closing) c.whole.letGo(0, true);
                        }
                    }
                }
            }
        }
    }
}
