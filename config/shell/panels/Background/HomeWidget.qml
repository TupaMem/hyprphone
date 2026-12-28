import "../../core"
import "../../core/functions/widgetGrid.js" as Grid
import "../../services"
import "../../widgets"
import QtQuick

/**
 * One widget on the home screen: it stands where the config says and goes there with weight.
 * WidgetEditor.qml moves and sizes it; `others` and `area` say where it may stand.
 */
Item {
    id: root

    required property var info // a line of HomeWidgets.all
    required property var editor
    readonly property var config: HomeWidgets.config(info)
    readonly property real s: Appearance.effectiveScale
    readonly property bool shown: HomeWidgets.shown(info)
    readonly property bool editing: GlobalStates.widgetsEditing
    readonly property bool chosen: editing && editor.chosen === root

    // ── Its place ──
    // The clock is held by the side it is aligned to and by its middle, so it does not wander
    // as the digits change; the others by their top left corner.
    readonly property bool isClock: info.key === "clock"
    readonly property string side: isClock ? (body.item?.alignment ?? "center") : "left"
    readonly property real holdX: side === "right" ? 1 : side === "center" ? 0.5 : 0
    readonly property real holdY: isClock ? 0.5 : 0
    width: body.width
    height: body.height
    // the size it has once it has taken it
    readonly property var full: info.sizes ? HomeWidgets.box(HomeWidgets.size(info)) : { w: width, h: height }

    readonly property var asked: {
        const c = root.config, w = root.full.w, h = root.full.h;
        const usual = {
            x: info.x < 0 ? (parent.width - w) / 2 : info.x * s,
            y: info.y < 0 ? (parent.height - h) / 2 : info.y * s
        };
        if (!isClock) return { x: c.desktopX === -1 ? usual.x : c.desktopX, y: c.desktopY === -1 ? usual.y : c.desktopY };
        const x = side === "right" ? c.desktopRightX : side === "center" ? c.desktopCenterX : c.desktopX;
        return {
            x: x === -1 ? usual.x : x - holdX * w,
            y: c.desktopCenterY !== -1 ? c.desktopCenterY - h / 2 : c.desktopY !== -1 ? c.desktopY : usual.y
        };
    }
    // where it rests: as asked, but on the screen (turned on its side it is another one)
    readonly property var place: ({
        x: inside(asked.x, full.w, parent.width), y: inside(asked.y, full.h, parent.height), w: full.w, h: full.h
    })
    function inside(at: real, size: real, all: real): real {
        return size > all ? (all - size) / 2 : Math.max(0, Math.min(at, all - size));
    }
    function putAt(x: real, y: real): void {
        const c = root.config, w = root.full.w, h = root.full.h;
        if (isClock) {
            c.desktopCenterX = x + w / 2;
            c.desktopRightX = x + w;
            c.desktopCenterY = y + h / 2;
        }
        c.desktopX = x;
        c.desktopY = y;
    }

    // ── Motion ──
    readonly property real homeX: place.x + holdX * full.w
    readonly property real homeY: place.y + holdY * full.h
    property bool live: false // the first places are taken at once
    property bool held: false
    x: atX.value - holdX * width
    y: atY.value - holdY * height
    Spring { id: atX; damping: 0.86 }
    Spring { id: atY; damping: 0.86 }
    onHomeXChanged: goHome()
    onHomeYChanged: goHome()
    function goHome(): void {
        if (root.held) return;
        for (const [spring, to] of [[atX, root.homeX], [atY, root.homeY]]) {
            if (!root.live) spring.jump(to);
            else if (spring.to !== to || spring.held) spring.glideTo(to);
        }
    }

    property real grabX: 0
    property real grabY: 0
    function grab(x: real, y: real): void {
        root.held = true;
        grabX = x - atX.value;
        grabY = y - atY.value;
        atX.grab(atX.value, true);
        atY.grab(atY.value, true);
    }
    function carry(x: real, y: real): void {
        atX.hold(x - grabX);
        atY.hold(y - grabY);
    }
    function drop(spot: var, vx: real, vy: real): void {
        atX.release(vx);
        atY.release(vy);
        root.held = false;
        if (spot) root.putAt(spot.x, spot.y);
        atX.glideTo(root.homeX);
        atY.glideTo(root.homeY);
    }
    readonly property var now: ({ x: x, y: y, w: full.w, h: full.h })

    // under the finger it is a little nearer; it comes and goes the same way
    Spring { id: lift; to: 0; response: 0.3; damping: 0.7; give: 0.2; rest: 0.004 }
    onHeldChanged: lift.glideTo(held ? 1 : 0)
    Spring { id: here; to: 0; response: 0.32; damping: 0.8; give: 0.2; rest: 0.004 }
    scale: (0.8 + 0.2 * here.value) * (1 + 0.05 * lift.value)
    opacity: Math.max(0, Math.min(1, here.value))
    visible: shown || here.value > 0
    z: held ? 1000 : 2 + Config.options.appearance.widgetZ.indexOf(info.id)

    // ── Shown, and given another size ──
    onShownChanged: {
        if (!live) here.jump(shown ? 1 : 0);
        else if (shown) arriving.restart();
        else {
            arriving.stop();
            here.glideTo(0);
            if (chosen) editor.chosen = null;
        }
    }
    // it has its size a moment after it was made
    Timer {
        id: arriving
        interval: 50
        onTriggered: {
            if (root.settle(root.info.sizes)) here.glideTo(1);
            else {
                HomeWidgets.show(root.info, false);
                root.editor.noRoom();
            }
        }
    }

    readonly property string size: HomeWidgets.size(info)
    property string sizeBefore: ""
    property bool sizing: false // by the finger: it settles when that lifts
    onSizeChanged: {
        const before = sizeBefore;
        // later: `place` has not heard of it yet
        if (live && shown && !sizing && !arriving.running && before !== size) Qt.callLater(() => root.sized(before));
        if (!sizing) sizeBefore = size;
    }
    // back to `before` when the new size has no room anywhere
    function sized(before: string): void {
        if (root.settle(null)) return;
        root.sizeBefore = before;
        HomeWidgets.setSize(root.info, before);
        root.editor.noRoom();
    }

    // Moves it to the nearest free place, unless it stands free already. `sizes`: smaller
    // ones to try when this one has no room.
    function settle(sizes: var): bool {
        const others = root.editor.placesBut(root), area = root.editor.area;
        if (Grid.free(root.place, area, others)) return true;
        const spot = Grid.nearest(root.place, area, others, root.s);
        if (spot) {
            root.putAt(spot.x, spot.y);
            return true;
        }
        const smaller = (sizes ?? []).slice(0, Math.max(0, (sizes ?? []).indexOf(root.size)));
        if (smaller.length === 0) return false;
        root.sizing = true;
        HomeWidgets.setSize(root.info, smaller[smaller.length - 1]);
        root.sizing = false;
        root.sizeBefore = root.size;
        return root.settle(smaller);
    }

    Connections {
        target: HomeWidgets
        function onPutBack(w) { if (w === root.info && root.shown) root.settle(null); }
    }

    // ── Its size by the finger, on the corner of the frame that is not held in place ──
    readonly property real cornerX: side === "right" ? 0 : 1
    property var start: null
    Spring { id: pullW; damping: 0.8 }
    Spring { id: pullH; damping: 0.8 }
    function startSize(x: real, y: real): void {
        root.sizing = true;
        root.start = { x: x, y: y, size: root.size, place: root.place, set: root.measures() };
        pullW.jump(root.width);
        pullH.jump(root.height);
    }
    function pullSize(x: real, y: real): void {
        const from = root.start, dx = x - from.x, dy = y - from.y, area = root.editor.area;
        if (root.info.sizes) {
            // the frame goes with the finger, the widget takes the nearest size it has
            const boxes = root.info.sizes.map(HomeWidgets.box), spare = 24 * root.s;
            const within = (v, all) => Math.max(Math.min(...all) - spare, Math.min(v, Math.max(...all) + spare));
            const w = within(from.place.w + dx, boxes.map(b => b.w)), h = within(from.place.h + dy, boxes.map(b => b.h));
            pullW.jump(w);
            pullH.jump(h);
            HomeWidgets.setSize(root.info, Grid.closest(root.info.sizes, w, h, root.s));
        } else if (root.isClock) {
            // as much bigger as the corner is further from the point the clock is held by
            const cx = (cornerX - holdX) * from.place.w, cy = (1 - holdY) * from.place.h;
            const most = Math.min(area.w / from.place.w, area.h / from.place.h);
            root.measure(from.set, Math.min(most, ((cx + dx) * cx + (cy + dy) * cy) / (cx * cx + cy * cy)));
        } else {
            root.config.customWidth = Math.round(Math.max(160 * root.s, Math.min(from.place.w + dx, area.w)));
        }
    }
    function endSize(): void {
        root.sizing = false;
        if (root.settle(null)) root.putAt(root.place.x, root.place.y);
        else {
            if (root.info.sizes) HomeWidgets.setSize(root.info, root.start.size);
            else root.measure(root.start.set, 1);
            root.editor.noRoom();
        }
        root.sizeBefore = root.size;
        pullW.glideTo(root.full.w);
        pullH.glideTo(root.full.h);
    }
    // what is set of the size, and the same `times` as big
    function measures(): var {
        if (!isClock) return { customWidth: root.config.customWidth };
        const set = {};
        for (const k in HomeWidgets.clockSizes[root.config.style]) set[k] = root.config[root.config.style][k];
        return set;
    }
    function measure(set: var, times: real): void {
        const look = isClock ? root.config[root.config.style] : root.config;
        for (const k in set) {
            const [least, most] = isClock ? HomeWidgets.clockSizes[root.config.style][k] : [0, Infinity];
            look[k] = Math.round(Math.max(least, Math.min(set[k] * times, most)));
        }
    }

    Component.onCompleted: {
        goHome();
        sizeBefore = size;
        here.jump(shown ? 1 : 0);
    }
    Timer {
        interval: 600
        running: Config.ready
        onTriggered: root.live = true
    }

    // ── The widget itself, and its frame while the home screen is changed ──
    Loader {
        id: body
        active: root.visible
        source: "../../widgets/" + root.info.source
    }

    readonly property bool pulled: info.sizes !== undefined && (sizing || pullW.running || pullH.running)
    readonly property real frameW: pulled ? pullW.value : width
    readonly property real frameH: pulled ? pullH.value : height
    Rectangle {
        anchors { left: parent.left; top: parent.top; margins: -6 * root.s }
        width: root.frameW + 12 * root.s
        height: root.frameH + 12 * root.s
        radius: (root.info.sizes ? 36 : 20) * root.s
        color: "transparent"
        border.width: (root.chosen ? 2.5 : 1) * root.s
        border.color: root.chosen ? Appearance.colors.colPrimary : Appearance.m3colors.m3outline
        opacity: root.editing ? 1 : 0
        visible: opacity > 0
        Behavior on opacity { NumberAnimation { duration: 180 } }
    }
}
