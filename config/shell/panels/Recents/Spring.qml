import QtQuick

/**
 * Hyprphone: a value on a spring that starts at the finger's speed, so letting go carries
 * the motion on instead of starting a new one. Stepped by its owner once per frame.
 */
QtObject {
    id: root

    property real value: 0
    property real velocity: 0
    property real target: 0
    // per second squared; the damping stops it without swinging past
    property real stiffness: 420
    readonly property real damping: 2 * Math.sqrt(stiffness)
    // the distance and speed below which it has arrived
    property real epsilon: 0.002
    readonly property bool settled: Math.abs(target - value) < epsilon && Math.abs(velocity) < epsilon * 10

    function step(dt: real): void {
        // small steps: a late frame must not make it unstable
        let left = Math.min(dt, 0.064), v = root.value, s = root.velocity;
        while (left > 0) {
            const h = Math.min(left, 0.004);
            s += (root.stiffness * (root.target - v) - root.damping * s) * h;
            v += s * h;
            left -= h;
        }
        root.value = v;
        root.velocity = s;
        if (root.settled) root.jump(root.target);
    }

    // there at once, at rest
    function jump(v: real): void {
        root.velocity = 0;
        root.target = v;
        root.value = v;
    }
}
