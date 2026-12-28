// node tests/widget_grid.js: where a widget lands on the home screen, core/functions/widgetGrid.js
const assert = require("assert"), fs = require("fs"), path = require("path"), vm = require("vm");
const file = path.join(__dirname, "../config/shell/core/functions/widgetGrid.js"), lib = { Math };
vm.runInNewContext(fs.readFileSync(file, "utf8").replace(/^\.pragma library$/m, ""), lib);
const same = (a, b) => assert.deepStrictEqual(JSON.parse(JSON.stringify(a)), b);

// the OnePlus 13's screen between the status bar and the dock
const area = { x: 12, y: 60, w: 456, h: 880 };
const at = (size, x, y) => ({ x, y, ...lib.box(size, 1) });

same(lib.box("3x1", 1), { w: 420, h: 108 });
same(lib.box("1x3", 1), { w: 132, h: 348 });
assert.strictEqual(lib.closest(["1x1", "2x1", "3x1"], 230, 100, 1), "2x1");
assert.strictEqual(lib.closest(["3x1", "1x3"], 200, 300, 1), "1x3");

// it settles in the columns, and stays off the status bar, the dock and the sides
same(lib.nearest(at("1x1", 40, 200), area, [], 1), at("1x1", 30, 204));
same(lib.nearest(at("3x1", 64, 420), area, [], 1), at("3x1", 30, 420));
same(lib.nearest(at("1x1", 400, -50), area, [], 1), at("1x1", 318, 60));
same(lib.nearest(at("2x2", 100, 2000), area, [], 1), at("2x2", 102, 712));

// on another widget: beside it, with the gap, and the other one does not move
const weather = at("3x1", 30, 300);
same(lib.nearest(at("3x1", 30, 330), area, [weather], 1), at("3x1", 30, 420));
same(lib.nearest(at("3x1", 30, 280), area, [weather], 1), at("3x1", 30, 180));
same(lib.nearest(at("1x1", 80, 300), area, [at("1x1", 30, 300)], 1), at("1x1", 174, 300));

// no room, too big
assert.strictEqual(lib.nearest(at("3x1", 30, 60), { ...area, h: 200 }, [at("1x1", 30, 100)], 1), null);
assert.strictEqual(lib.nearest({ x: 0, y: 0, w: 500, h: 50 }, area, [], 1), null);

// every landing is free, whatever is in the way
let seed = 7;
const rnd = n => (seed = seed * 16807 % 2147483647) % n;
for (let i = 0; i < 300; i++) {
    const others = Array.from({ length: rnd(5) }, () => at(["1x1", "2x1", "3x1", "2x2"][rnd(4)], rnd(400), 60 + rnd(700)));
    const place = lib.nearest(at(["1x1", "2x1", "3x2", "1x3"][rnd(4)], rnd(480) - 60, rnd(1056) - 60), area, others, 1);
    if (place) assert(lib.free(place, area, others) && !others.some(o => lib.clash(place, o, 11)), JSON.stringify([place, others]));
}
console.log("ok:   widget places");
