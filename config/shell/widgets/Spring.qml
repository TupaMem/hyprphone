import QtQuick

/**
 * hyprphone: a value with weight. Let go at some speed it goes on at that speed, slows down
 * and settles; caught on its way it stays where it is, under the finger.
 *
 *   grab(at)    a finger takes it. It is drawn towards the finger's place, not jumping there;
 *               with `keep` it stays as far from the finger as it was
 *   hold(at)    the finger is there now
 *   release(v)  the finger lifted at speed v (units per second); then say where to:
 *   glideTo(x)  settle at x, going on from the present place and speed. Also mid-way.
 *   shift(x)    its resting place is x now: move there at once, with any motion it has
 *   jump(x)     be at x, at rest
 *
 * The motion is worked out exactly for any frame time, so a late frame cannot shake it.
 */
FrameAnimation {
    id: root

    property real to: 0 // where it goes, or the finger while held
    property real offset: 0 // how far it is from there
    property real velocity: 0
    property real value: to // to + offset, set once a change is complete
    property bool held: false

    // seconds: how heavy it is. Half of this and it is nearly there, all of it and it rests
    property real response: 0.36
    // 1 stops without swinging past; 0.8 swings past a little
    property real damping: 1
    // how far a hard flick may push it past its place
    property real give: 12
    // nearer than this it has arrived
    property real rest: 0.4
    signal arrived()

    readonly property real catchUp: 0.16 // the response while a finger draws it
    property real pace: response

    running: false

    function grab(at: real, keep: bool): void {
        const v = root.value;
        root.to = at;
        root.offset = v - at;
        root.velocity = 0;
        root.pace = root.catchUp;
        root.held = true;
        root.value = v;
        root.running = !keep && root.offset !== 0;
    }
    function hold(at: real): void {
        if (root.held) root.shift(at);
    }
    function shift(target: real): void {
        root.to = target;
        root.value = target + root.offset;
    }
    function release(speed: real): void {
        root.held = false;
        root.velocity = speed;
    }
    function glideTo(target: real): void {
        const v = root.value;
        root.held = false;
        root.to = target;
        root.offset = v - target;
        // a flick too fast to stop in time makes it arrive sooner, not hit a wall
        const w = 2 * Math.PI / root.response, distance = Math.abs(root.offset);
        const towards = root.offset * root.velocity < 0 ? Math.abs(root.velocity) : 0;
        root.pace = 2 * Math.PI / Math.max(w, Math.min(3 * w, towards / Math.max(1e-6, distance + 2.7 * root.give)));
        root.running = true;
    }
    function jump(target: real): void {
        root.running = false;
        root.held = false;
        root.velocity = 0;
        root.offset = 0;
        root.shift(target);
    }

    onTriggered: {
        // after a long gap go on from here rather than skip ahead
        const t = Math.min(frameTime, 0.034), w = 2 * Math.PI / root.pace;
        const x = root.offset, v = root.velocity, z = root.held ? 1 : root.damping;
        if (z < 1) {
            const d = w * Math.sqrt(1 - z * z), e = Math.exp(-z * w * t), b = (v + z * w * x) / d;
            const s = Math.sin(d * t), c = Math.cos(d * t);
            const next = e * (x * c + b * s);
            root.velocity = e * d * (b * c - x * s) - z * w * next;
            root.offset = next;
        } else {
            const e = Math.exp(-w * t), b = v + w * x;
            const next = (x + b * t) * e;
            root.velocity = b * e - w * next;
            root.offset = next;
        }
        if (Math.abs(root.offset) < root.rest && Math.abs(root.velocity) < 20 * root.rest) {
            root.offset = 0;
            root.velocity = 0;
            root.value = root.to;
            root.running = false;
            if (!root.held) root.arrived();
        } else root.value = root.to + root.offset;
    }
}
