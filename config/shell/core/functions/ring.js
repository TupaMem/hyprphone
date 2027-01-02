.pragma library

// The ring of the terminal's menu (services/TerminalMenu.qml): where it goes and which of its
// buttons a finger means. No QML in here, so tests/ring.js runs it with node. Lengths are
// logical px on the 480 px wide screen; buttons are counted clockwise from the top.

const REACH = 72;   // from the middle to the middle of a button
const BUTTON = 32;  // a button's radius
const PLATE = REACH + BUTTON + 8;
const TAP = 12;     // a finger that moved less than this only touched
const NEED = 44;    // this far into a direction means the button there
const NEED_CAREFUL = 58; // ... and this far for the one that stops a program
const LEAST = 14;   // the least there is, next to an edge
const GAP = 16;

const clamp = (v, lo, hi) => Math.max(lo, Math.min(Math.max(lo, hi), v));
const turnOf = (i, n) => 2 * Math.PI * i / n;

// The middle of a button, from the middle of the ring
function button(i, n) {
    return { x: REACH * Math.sin(turnOf(i, n)), y: -REACH * Math.cos(turnOf(i, n)) };
}

// The middle of a ring opened at `at`, so that all of it is inside of `box`
function place(at, box) {
    return { x: clamp(at.x, box.x0 + PLATE, box.x1 - PLATE), y: clamp(at.y, box.y0 + PLATE, box.y1 - PLATE) };
}

// ... and beside a selection whose lines go from `top` to `foot`: under it, over it, or, with
// room for neither, where the finger lifted
function beside(at, top, foot, box) {
    const handle = 34; // hangs under the last line
    if (foot + handle + 2 * PLATE <= box.y1) return place({ x: at.x, y: foot + handle + PLATE }, box);
    if (top - GAP / 2 - 2 * PLATE >= box.y0) return place({ x: at.x, y: top - GAP / 2 - PLATE }, box);
    return place(at, box);
}

// How far the finger has to go in a direction: less where the screen ends before that
function need(from, way, careful, screen) {
    const room = Math.min(way.x > 0.01 ? (screen.w - from.x) / way.x : way.x < -0.01 ? from.x / -way.x : Infinity,
        way.y > 0.01 ? (screen.h - from.y) / way.y : way.y < -0.01 ? from.y / -way.y : Infinity);
    return Math.max(LEAST, Math.min(careful ? NEED_CAREFUL : NEED, 0.6 * room));
}

// Which button a finger means that came down at `from` and is at `at`; -1 for none. What counts
// is the way it went, so that a hand that knows the ring need not look, and the ring may have
// been moved away from an edge. A finger on a button as it is drawn means that one.
function pick(from, at, middle, n, careful, screen) {
    const dx = at.x - from.x, dy = at.y - from.y, far = Math.hypot(dx, dy);
    if (far < TAP) return -1;
    const under = touched(at, middle, n);
    if (under >= 0 && (under !== careful || far >= NEED_CAREFUL * 0.6)) return under;
    const turn = Math.atan2(dx, -dy), half = Math.PI / n;
    let best = -1, least = Infinity;
    for (let i = 0; i < n; i++) {
        const off = Math.abs(Math.atan2(Math.sin(turn - turnOf(i, n)), Math.cos(turn - turnOf(i, n))));
        // the careful one has a narrower share, and its neighbours what that leaves
        const share = off + (i === careful ? half * 0.2 : 0);
        if (share < least) { least = share; best = i; }
    }
    const way = { x: dx / far, y: dy / far };
    return far >= need(from, way, best === careful, screen) ? best : -1;
}

// The button a finger is on, as drawn
function touched(at, middle, n) {
    for (let i = 0; i < n; i++) {
        const b = button(i, n);
        if (Math.hypot(at.x - middle.x - b.x, at.y - middle.y - b.y) <= BUTTON) return i;
    }
    return -1;
}

// Which end of a selection a finger takes: "start", "end" or "". The handles hang under the
// ends, to the left of the first and to the right of the last, and are bigger to a finger than
// they look.
function handle(at, start, end) {
    const far = (tip, way) => {
        if (!tip) return Infinity;
        const dx = (at.x - tip.x) * way, dy = at.y - tip.y;
        return dx >= -14 && dx <= 40 && dy >= -10 && dy <= 44 ? Math.hypot(dx - 11, dy - 11) : Infinity;
    };
    const a = far(start, -1), b = far(end, 1);
    return a === Infinity && b === Infinity ? "" : a < b ? "start" : "end";
}
const handleBox = (tip, way) => way < 0 ? [tip.x - 40, tip.y - 10, tip.x + 14, tip.y + 44] : [tip.x - 14, tip.y - 10, tip.x + 40, tip.y + 44];
