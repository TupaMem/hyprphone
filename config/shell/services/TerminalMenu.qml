pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import "../core"
import "../core/functions/ring.js" as Ring
import "."

// hyprphone: a finger in a terminal. touch-shell hands over a finger that rested on the text
// (`hold`, touch/src/engine.rs); taps and scrolls stay the terminal's. From there:
//
//   it goes on at once      it selects, whole words at a time
//   it rests on             the ring opens around it: a swipe onto a button and a lift does
//                           that, back to the middle calls it off
//   it lifts without a way  the ring stays and is tapped or swiped; a touch beside it closes it
//
// After a selection the ring comes by itself, and the handles move the ends of it. The
// selection is kitty's own (KittyLink); other terminals have the ring without it, and get
// their keys from touch-shell. Drawn by panels/Gestures/TerminalRing.qml.
Singleton {
    id: root

    // "", "held" (selected a word, waits), "select", "ring", "handle": what the finger does
    property string finger: ""
    property var from: ({ x: 0, y: 0 }) // where the finger began, logical px of the screen
    property var at: ({ x: 0, y: 0 })
    property real far: 0 // the farthest it has been from there

    // ── The ring ──
    property int level: 0 // 0 closed, 1 the first, 2 the one behind Ctrl
    property int ring: 1 // the one that is open, or was: its buttons stay while it closes
    onLevelChanged: if (root.level > 0) root.ring = root.level
    property var middle: ({ x: 240, y: 500 })
    property int chosen: -1
    readonly property var letters: Array.from(Config.options.phone?.terminalCtrl ?? ["C", "R", "L", "Z", "D"])
    readonly property var buttons: root.ring === 2 ? root.letters.map(l => ({ letter: l, text: root.meaning[l] ?? "", can: true })) : [
        { id: "stop", icon: "stop_circle", text: I18nService.tr("Stop"), can: root.busy,
          say: !root.busy ? I18nService.tr("Nothing is running") : root.runs !== "" ? I18nService.tr("Stop %1").arg(root.runs) : "Ctrl+C" },
        { id: "copy", icon: "content_copy", text: I18nService.tr("Copy"), can: root.selected,
          say: root.selected ? I18nService.tr("Copy") : root.linked ? I18nService.tr("Nothing is selected")
              : root.kitty ? I18nService.tr("Start kitty anew to select text") : I18nService.tr("Only kitty can select text") },
        { id: "ctrl", icon: "", text: "Ctrl", can: true, say: I18nService.tr("Ctrl and a letter") },
        { id: "paste", icon: "content_paste", text: I18nService.tr("Paste"), can: true, say: I18nService.tr("Paste") }
    ]
    readonly property var meaning: ({
        A: I18nService.tr("Line start"), C: I18nService.tr("Stop"), D: I18nService.tr("End"), E: I18nService.tr("Line end"),
        K: I18nService.tr("Cut the rest"), L: I18nService.tr("Clear"), R: I18nService.tr("History"), U: I18nService.tr("Cut the line"),
        W: I18nService.tr("Cut the word"), X: I18nService.tr("Exit"), Z: I18nService.tr("Pause")
    })
    readonly property int careful: root.level === 1 ? 0 : -1
    readonly property string caption: {
        const b = root.buttons[root.chosen];
        return !b ? "" : b.letter ? `Ctrl+${b.letter}` + (b.text ? `  ${b.text}` : "") : b.say;
    }
    // a button did its work, for the picture of it
    signal done(int button)

    // ── The terminal ──
    property bool kitty: false
    readonly property bool linked: root.kitty && KittyLink.connected
    property rect window: Qt.rect(0, 0, 480, 1056)
    property bool busy: false // perhaps: only kitty knows when nothing runs
    property string runs: "" // the program in front, if that is known
    property bool selected: false
    property bool mine: false // selected by this touch
    property var start: null // the feet of the ends of the selection, null while out of sight
    property var end: null
    property real line: 0.02 // a line's height, of the window's
    property string which: "" // the handle in the hand
    property var grip: ({ x: 0, y: 0 }) // from the finger to its tip

    readonly property bool handles: root.selected && !root.away && root.finger !== "held" && root.finger !== "select"
    property bool away: false // not where they were: the text is being scrolled
    // something is there that Back takes away
    readonly property bool open: root.level > 0 || root.selected

    readonly property real w: PhoneConfig.screenWidth
    readonly property real h: PhoneConfig.screenHeight
    readonly property var box: ({ x0: 6, y0: Appearance.sizes.statusBarHeightCurrent + 50, x1: root.w - 6, y1: root.h - 20 })

    function place(p: var): var { return { x: p[0] * root.w, y: p[1] * root.h }; }
    function inWindow(p: var): var { return [(p.x - root.window.x) / root.window.width, (p.y - root.window.y) / root.window.height]; }
    function onScreen(p: var): var { return p ? { x: root.window.x + p[0] * root.window.width, y: root.window.y + p[1] * root.window.height } : null; }

    function know(s: var): void {
        if (s.selected === undefined) return;
        const start = root.onScreen(s.start), end = root.onScreen(s.end);
        const same = (a, b) => a?.x === b?.x && a?.y === b?.y;
        // while a finger has it, an end that crosses the other leaves nothing for a moment
        if (s.selected || (root.finger !== "handle" && root.finger !== "select")) root.selected = s.selected;
        root.away = root.away && !(same(start, root.start) && same(end, root.end));
        root.start = start;
        root.end = end;
        root.line = s.line;
        root.busy = s.busy;
        root.runs = s.runs;
    }

    // ── What the finger does ──
    function rest(x: real, y: real): void {
        root.hide();
        root.mine = false;
        root.touch({ x: x, y: y }, "held");
        if (root.kitty) KittyLink.ask(["word", ...root.inWindow(root.from)], s => { root.mine = !s.kept; root.know(s); });
        patience.restart();
    }
    function touch(p: var, what: string): void {
        root.from = p;
        root.at = p;
        root.far = 0;
        root.finger = what;
    }
    function land(p: var): void {
        if (root.level > 0 && Math.hypot(p.x - root.middle.x, p.y - root.middle.y) <= Ring.PLATE) {
            root.touch(p, "ring");
            root.choose(Ring.touched(p, root.middle, root.buttons.length));
            return;
        }
        root.which = root.handles ? Ring.handle(p, root.start, root.end) : "";
        if (root.which === "") return;
        root.level = 0;
        const tip = root.which === "start" ? root.start : root.end;
        root.grip = { x: tip.x - p.x, y: tip.y - p.y - root.line * root.window.height / 2 };
        root.touch(p, "handle");
        KittyLink.ask(["grab", root.which], null);
    }
    function move(p: var): void {
        root.at = p;
        root.far = Math.max(root.far, Math.hypot(p.x - root.from.x, p.y - root.from.y));
        if (root.finger === "held" && root.far > 10) {
            patience.stop();
            if (root.linked) root.finger = "select";
            else root.openRing(1, root.from, true);
        }
        if (root.finger === "ring") root.aim();
        else if (root.finger === "select" || root.finger === "handle") root.drag();
    }
    function lift(): void {
        const was = root.finger;
        patience.stop();
        dwell.stop();
        root.finger = "";
        if (root.linked && ["held", "select", "handle"].includes(was)) KittyLink.ask(["drop"], s => { root.know(s); root.offer(); });
        else if (was === "held") root.offer();
        else if (was === "ring") {
            if (root.chosen >= 0) root.press(root.chosen);
            else if (root.far < Ring.TAP && root.fresh) root.fresh = false; // it stays, for a tap
            else root.callOff();
        }
    }
    // a selection is dragged on by a finger that stays above or below the text, too
    function drag(): void {
        const aim = root.finger === "handle" ? { x: root.at.x + root.grip.x, y: root.at.y + root.grip.y } : root.at;
        KittyLink.follow([root.finger === "handle" ? "drag" : "extend", ...root.inWindow(aim)], root.know);
    }
    Timer {
        interval: 90
        repeat: true
        running: (root.finger === "select" || root.finger === "handle")
            && (root.at.y < root.window.y + 12 || root.at.y > root.window.y + root.window.height - 12)
        onTriggered: root.drag()
    }

    // the rest after the rest: the ring
    Timer { id: patience; interval: 300; onTriggered: root.openRing(1, root.at, true) }
    property bool fresh: false // opened by the finger that is down

    function openRing(level: int, p: var, held: bool): void {
        root.chosen = -1;
        root.middle = Ring.place(p, root.box);
        root.level = level;
        if (!held) return;
        root.fresh = true;
        root.touch(p, "ring");
        TouchStream.say("tick");
    }
    // beside what was selected, with no finger down
    function offer(): void {
        if (root.level > 0) return;
        const top = (root.start?.y ?? root.window.y) - root.line * root.window.height, foot = root.end?.y ?? root.window.y + root.window.height;
        root.chosen = -1;
        root.fresh = false;
        root.middle = root.selected ? Ring.beside(root.at, top, foot, root.box) : Ring.place(root.at, root.box);
        root.level = 1;
    }
    function choose(i: int): void {
        if (i === root.chosen) return;
        root.chosen = i;
        if (root.buttons[i]?.can) TouchStream.say("tick");
    }
    function aim(): void {
        root.choose(Ring.pick(root.from, root.at, root.middle, root.buttons.length, root.careful, { w: root.w, h: root.h }));
        // the second ring opens where the finger comes to rest on Ctrl, not while it passes
        if (root.buttons[root.chosen]?.id !== "ctrl") dwell.stop();
        else if (!dwell.running || Math.hypot(root.at.x - dwell.at.x, root.at.y - dwell.at.y) > 5) {
            dwell.at = root.at;
            dwell.restart();
        }
    }
    Timer {
        id: dwell
        property var at: ({ x: 0, y: 0 })
        interval: 130
        onTriggered: root.openRing(2, root.at, true)
    }

    function press(i: int): void {
        const b = root.buttons[i];
        if (b.id === "ctrl") {
            root.fresh = false;
            root.openRing(2, root.at, false);
            return;
        }
        if (!b.can) {
            root.callOff();
            return;
        }
        root.done(i);
        root.level = 0;
        if (b.id === "copy") root.copy();
        else if (b.id === "paste") root.paste();
        else root.key("ctrl+" + (b.letter ?? "c").toLowerCase());
        root.release();
    }
    // what only this touch selected goes with it
    function release(): void {
        if (root.mine && root.selected && root.linked) KittyLink.ask(["clear"], null);
        if (root.mine) root.selected = false;
    }
    function callOff(): void {
        root.level = 0;
        root.release();
    }
    // Back
    function dismiss(): void {
        root.level = 0;
        root.mine = true;
        root.release();
    }
    // out of sight; what is selected stays so
    function hide(): void {
        patience.stop();
        dwell.stop();
        root.finger = "";
        root.level = 0;
        root.selected = false;
    }

    // ── What the buttons do ──
    function key(keys: string): void {
        if (root.linked) KittyLink.ask(["key", keys], null);
        else TouchStream.say("key " + keys);
    }
    function copy(): void {
        root.mine = false; // it goes with the copy
        root.selected = false;
        KittyLink.ask(["copy"], answer => {
            clipboard.text = answer.text ?? "";
            if (clipboard.text !== "") clipboard.running = true;
        });
    }
    Process {
        id: clipboard
        property string text: ""
        command: ["wl-copy", "--type", "text/plain;charset=utf-8"]
        stdinEnabled: true
        onStarted: {
            write(text);
            stdinEnabled = false; // that was all
        }
        onExited: code => {
            stdinEnabled = true;
            SnackbarService.show(code === 0 ? I18nService.tr("Copied") : I18nService.tr("Could not copy"));
        }
    }
    function paste(): void {
        if (!root.linked) {
            TouchStream.say("key ctrl+shift+v");
            return;
        }
        KittyLink.ask(["paste"], answer => {
            if (answer.empty) SnackbarService.show(I18nService.tr("There is no text to paste"));
            if (!answer.ask) return;
            DialogService.requestConfirmation({
                titleText: I18nService.trn("Paste %1 line?", "Paste %1 lines?", answer.ask),
                messageText: I18nService.tr("The program in the terminal takes them as if they were typed: commands would run at once, one after the other."),
                confirmText: I18nService.tr("Paste"),
                iconText: "content_paste"
            }, () => KittyLink.ask(["paste", "anyway"], null), () => {});
        });
    }

    // ── The selection may go, move with the text, and the program end, without a finger ──
    Timer {
        id: watch
        property int looks: 0
        interval: looks < 24 ? 250 : 1000
        repeat: true
        running: root.linked && root.open && root.finger === "" && ScreenPower.lit
        onRunningChanged: looks = 0
        onTriggered: {
            looks++;
            KittyLink.follow(["state"], root.know);
        }
    }

    // another window is in front
    Connections {
        target: Hyprland
        enabled: root.open
        function onRawEvent(event) { if (["activewindowv2", "workspace"].includes(event.name)) root.hide(); }
    }
    Component.onCompleted: Quickshell.execDetached(["sh", Quickshell.shellPath("scripts/terminal/kitty.sh"), "first"])

    // ── touch-shell ──
    // the parts where a finger is ours
    readonly property var own: {
        const parts = [];
        if (root.level > 0) parts.push([root.middle.x - Ring.PLATE, root.middle.y - Ring.PLATE, root.middle.x + Ring.PLATE, root.middle.y + Ring.PLATE]);
        if (root.handles && root.start) parts.push(Ring.handleBox(root.start, -1));
        if (root.handles && root.end) parts.push(Ring.handleBox(root.end, 1));
        return parts.map(p => [p[0] / root.w, p[1] / root.h, p[2] / root.w, p[3] / root.h].map(v => v.toFixed(4)).join(" ")).join(" ");
    }
    onOwnChanged: TouchStream.say(("own " + root.own).trim())
    Timer { id: settled; interval: 400; onTriggered: TouchStream.say("look") }
    Connections {
        target: OnScreenKeyboard
        function onVisibleChanged() { settled.restart(); }
    }
    Connections {
        target: TouchStream
        function onHeard(word, args) {
            if (word === "hello") {
                TouchStream.say("terminal 1");
            } else if (word === "lost") {
                root.hide();
            } else if (word === "nav" && args[0] === "start" && !BackNavigation.active) {
                root.hide();
            } else if (word === "hold") {
                const n = args.slice(1).map(Number);
                switch (args[0]) {
                case "window":
                    root.kitty = args[1] === "kitty";
                    root.window = Qt.rect(n[2] * root.w, n[3] * root.h, (n[4] - n[2]) * root.w, (n[5] - n[3]) * root.h);
                    if (root.kitty) KittyLink.attach(args[2]);
                    break;
                case "start":
                    root.rest(n[0] * root.w, n[1] * root.h);
                    break;
                case "runs":
                    if (root.linked) break; // it knows better, by its tabs
                    root.busy = true;
                    // one pty: its programs, without what only leads to them
                    root.runs = args.length !== 2 ? "" : args[1].split(",").filter(p => !/^(sudo|doas|ba|fi|z|da|k|)sh$|^(sudo|doas|nu|elvish|xonsh)$/.test(p)).join(", ");
                    break;
                case "touch":
                    root.land({ x: n[0] * root.w, y: n[1] * root.h });
                    break;
                case "move":
                    root.move({ x: n[0] * root.w, y: n[1] * root.h });
                    break;
                case "end":
                    if (args[1] === "1") root.lift();
                    else root.hide();
                    break;
                case "away":
                    root.level = 0;
                    root.away = true;
                    break;
                }
            }
        }
    }
}
