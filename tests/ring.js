// node tests/ring.js: the terminal's ring, core/functions/ring.js
const assert = require("assert"), fs = require("fs"), path = require("path"), vm = require("vm");
const lib = {};
const source = fs.readFileSync(path.join(__dirname, "../config/shell/core/functions/ring.js"), "utf8").replace(/^\.pragma library$/m, "");
vm.runInNewContext(source + "\nthis.PLATE = PLATE; this.REACH = REACH; this.BUTTON = BUTTON;", lib);

const screen = { w: 480, h: 1056 }, box = { x0: 6, y0: 48, x1: 474, y1: 1040 };
const UP = 0, RIGHT = 1, DOWN = 2, LEFT = 3, WAYS = [[0, -1], [1, 0], [0, 1], [-1, 0]];
const go = (from, way, far) => ({ x: from.x + way[0] * far, y: from.y + way[1] * far });
const pick = (from, at, n = 4, careful = UP) => lib.pick(from, at, lib.place(from, box), n, careful, screen);

// wherever the ring opens it is whole, and a swipe means its direction. In a corner, where
// the ring had to move both ways, a button as drawn can lie in the way: then that one counts
for (let x = 2; x < 480; x += 7) for (let y = 50; y < 1050; y += 25) {
    const from = { x, y }, m = lib.place(from, box);
    assert(m.x - lib.PLATE >= box.x0 && m.x + lib.PLATE <= box.x1 && m.y - lib.PLATE >= box.y0 && m.y + lib.PLATE <= box.y1, `${x},${y}`);
    if (m.x !== x && m.y !== y) continue;
    for (const i of [UP, RIGHT, DOWN, LEFT]) {
        const room = [y, 480 - x, 1056 - y, x][i];
        if (room < 20) continue; // no swipe that way from there
        assert.strictEqual(pick(from, go(from, WAYS[i], Math.min(room - 1, 110))), i, `${x},${y} way ${i}`);
    }
}
const mid = { x: 240, y: 500 };
assert.strictEqual(pick(mid, mid), -1);
assert.strictEqual(pick(mid, go(mid, WAYS[RIGHT], 30)), -1, "not far enough");
assert.strictEqual(pick(mid, go(mid, WAYS[RIGHT], 46)), RIGHT);
// stopping a program takes more: farther, and straighter
assert.strictEqual(pick(mid, go(mid, WAYS[UP], 38)), -1);
assert.strictEqual(pick(mid, go(mid, WAYS[UP], 60)), UP);
assert.strictEqual(pick(mid, { x: 240 + 52, y: 500 - 58 }), RIGHT, "a slanted one is its neighbour's");
// a finger on a drawn button means it, though the ring had to move from the edge
const edge = { x: 20, y: 500 }, ring = lib.place(edge, box), top = lib.button(UP, 4);
assert(ring.x > 100);
assert.strictEqual(pick(edge, { x: ring.x + top.x, y: ring.y + top.y }), UP);
// back to where it began is nothing
assert.strictEqual(pick(mid, { x: 243, y: 497 }), -1);
// five letters, none of them careful
for (let i = 0; i < 5; i++) {
    const b = lib.button(i, 5);
    assert.strictEqual(pick(mid, { x: 240 + b.x, y: 500 + b.y }, 5, -1), i);
    assert.strictEqual(pick(mid, { x: 240 + 2 * b.x, y: 500 + 2 * b.y }, 5, -1), i, "past it");
}
// beside a selection: under it, over it, or at the finger
assert(lib.beside(mid, 480, 500, box).y - lib.PLATE > 500);
assert(lib.beside(mid, 980, 1000, box).y + lib.PLATE < 980);
assert.deepStrictEqual({ ...lib.beside(mid, 50, 1040, box) }, mid);
// the handles, also of a selection one letter wide
const a = { x: 100, y: 300 }, b = { x: 109, y: 300 };
assert.strictEqual(lib.handle({ x: 88, y: 312 }, a, b), "start");
assert.strictEqual(lib.handle({ x: 121, y: 312 }, a, b), "end");
assert.strictEqual(lib.handle({ x: 200, y: 312 }, a, b), "");
assert.strictEqual(lib.handle({ x: 121, y: 312 }, null, null), "");
console.log("ok:   the terminal's ring");
