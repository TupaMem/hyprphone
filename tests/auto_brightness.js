// node tests/auto_brightness.js: brightness from the light around, core/functions/autoBrightness.js
const assert = require("assert"), fs = require("fs"), path = require("path"), vm = require("vm");
const file = path.join(__dirname, "../config/shell/core/functions/autoBrightness.js"), lib = { Math };
vm.runInNewContext(fs.readFileSync(file, "utf8").replace(/^\.pragma library$/m, ""), lib);
const near = (a, b, by = 0.005) => assert(Math.abs(a - b) <= by, `${a} is not ${b}`);

// the curve: through its points, never down, within what the slider can do
for (const [lux, part] of lib.CURVE) near(lib.level(lux, 0), part);
for (const bias of [-1, -0.3, 0, 0.6, 1])
    for (let lux = 0, last = 0; lux < 40000; lux = lux * 1.2 + 1) {
        const l = lib.level(lux, bias);
        assert(l >= last && l >= 0.02 && l <= 1, `${lux} ${bias}: ${l}`);
        last = l;
    }

// what the user chose comes out again in the same light, and moves the rest the same way
for (const [lux, chosen] of [[50, 0.25], [50, 0.06], [600, 0.6], [2, 0.03], [5000, 0.5]]) {
    const bias = lib.biasFor(lux, chosen);
    near(lib.level(lux, bias), chosen, 0.01);
    assert.strictEqual(lib.level(300, bias) > lib.level(300, 0), chosen > lib.level(lux, 0));
}
for (const chosen of [0, 0.02, 1]) for (const lux of [0, 50, 90000]) assert(Math.abs(lib.biasFor(lux, chosen)) <= 1);

// plays [ms, lux] readings, with the timer the service keeps; returns [ms, ambient] changes
function play(readings, end) {
    const s = lib.start(), out = [];
    let due = -1;
    const plan = now => { const w = lib.wait(s, now); due = w < 0 ? -1 : now + w; };
    const until = t => { while (due >= 0 && due <= t) { const at = due; if (lib.settle(s, at)) out.push([at, s.ambient]); plan(at); } };
    for (const [t, lux] of readings) { until(t); if (lib.reading(s, lux, t)) out.push([t, s.ambient]); plan(t); }
    until(end);
    return out;
}
const same = (a, b) => assert.strictEqual(JSON.stringify(a), JSON.stringify(b));
same(play([[0, 100]], 60000), [[0, 100]]);                                        // the first one counts at once
same(play([[0, 100], [1000, 120], [2000, 80], [3000, 110]], 60000), [[0, 100]]);  // about the same light
same(play([[0, 100], [5000, 5], [7000, 100]], 60000), [[0, 100]]);                // a hand over the sensor
same(play([[0, 100], [5000, 3000], [5600, 100]], 60000), [[0, 100]]);             // a flash
same(play([[0, 100], [5000, 800]], 60000), [[0, 100], [6500, 800]]);              // the lamp goes on
same(play([[0, 100], [5000, 0]], 60000), [[0, 100], [9000, 0]]);                  // and off
same(play([[0, 0], [5000, 2]], 60000), [[0, 0]]);                                 // noise in the dark
let steps = play([[0, 20], [1000, 200], [1500, 2000], [2000, 20000]], 60000);     // out of the door
assert(steps.length <= 4 && steps[steps.length - 1][1] === 20000 && steps[steps.length - 1][0] < 6000, JSON.stringify(steps));
// flicker around a limit does not end in one change after another
steps = play(Array.from({ length: 600 }, (_, i) => [i * 100, i % 2 ? 135 : 95]), 60000);
assert(steps.length <= 2, JSON.stringify(steps));

// after a choice of the user nothing moves until the light is another one
const s = lib.start();
lib.reading(s, 100, 0); lib.reading(s, 500, 1000); lib.hold(s, 1200);
assert.strictEqual(s.ambient, 500); assert.strictEqual(lib.wait(s, 1200), -1);
lib.reading(s, 550, 2000); assert.strictEqual(lib.wait(s, 2000), -1);
lib.reading(s, 5000, 3000); assert.strictEqual(lib.wait(s, 3000), 1500);
console.log("ok:   automatic brightness");
