// node tests/night.js: when it is night, core/functions/night.js
process.env.TZ = "Asia/Vladivostok";
const assert = require("assert"), fs = require("fs"), path = require("path"), vm = require("vm");
const file = path.join(__dirname, "../config/shell/core/functions/night.js"), lib = { Date, Math };
vm.runInNewContext(fs.readFileSync(file, "utf8").replace(/^\.pragma library$/m, ""), lib);
const at = (text) => new Date(text).getTime();
const near = (ms, text) => assert(Math.abs(ms - at(text)) < 3 * 60000, `${new Date(ms)} is not ${text}`);

// Vladivostok (UTC+10), and the far north
const home = { lat: 43.12, lon: 131.89 };
let s = lib.sun(at("2026-12-27T20:00:00+10:00"), home.lat, home.lon);
near(s.rise, "2026-12-27T08:42:00+10:00"); near(s.set, "2026-12-27T17:44:00+10:00");
s = lib.sun(at("2026-06-21T09:00:00+10:00"), home.lat, home.lon);
near(s.rise, "2026-06-21T05:32:00+10:00"); near(s.set, "2026-06-21T20:57:00+10:00");
assert.strictEqual(lib.sun(at("2026-06-21T12:00:00+10:00"), 69.6, 131), null); // no sunset
assert.strictEqual(lib.sun(at("2026-12-21T12:00:00+10:00"), 69.6, 131), null); // no sunrise

// hours of the clock, over midnight and within a day
const own = { kind: "own", from: "22:00", to: "07:00" };
let n = lib.look(at("2026-12-27T23:30:00+10:00"), own, null);
assert(n.inside); near(n.last, "2026-12-27T22:00:00+10:00"); near(n.offAt, "2026-12-28T07:00:00+10:00"); near(n.onAt, "2026-12-28T22:00:00+10:00");
n = lib.look(at("2026-12-27T03:00:00+10:00"), own, null);
assert(n.inside); near(n.from, "2026-12-26T22:00:00+10:00");
n = lib.look(at("2026-12-27T12:00:00+10:00"), own, null);
assert(!n.inside); near(n.last, "2026-12-27T07:00:00+10:00"); near(n.onAt, "2026-12-27T22:00:00+10:00");
n = lib.look(at("2026-12-27T13:30:00+10:00"), { kind: "own", from: "13:00", to: "14:00" }, null);
assert(n.inside); near(n.to, "2026-12-27T14:00:00+10:00");
// the very minutes of a change
assert(lib.look(at("2026-12-27T22:00:00+10:00"), own, null).inside);
assert(!lib.look(at("2026-12-27T07:00:00+10:00"), own, null).inside);

// the sun: with a place its own times, without one the hours
n = lib.look(at("2026-12-27T19:00:00+10:00"), { kind: "sun" }, home);
assert(n.inside); near(n.from, "2026-12-27T17:44:00+10:00"); near(n.to, "2026-12-28T08:42:00+10:00");
near(lib.look(at("2026-12-27T19:00:00+10:00"), { kind: "sun" }, null).onAt, "2026-12-27T22:00:00+10:00");
near(lib.look(at("2026-06-21T12:00:00+10:00"), { kind: "sun" }, { lat: 69.6, lon: 131 }).onAt, "2026-06-21T22:00:00+10:00");

// a hand holds until the next change, then the night has its way again
n = lib.look(at("2026-12-27T23:30:00+10:00"), own, null);
assert(lib.follows(n, 0) && lib.follows(n, at("2026-12-27T21:00:00+10:00")) && !lib.follows(n, at("2026-12-27T23:00:00+10:00")));

// it comes and goes slowly
const strong = (time, hand) => { const t = at(time); return lib.strength(t, lib.look(t, own, null), hand ? at(hand) : 0); };
assert.strictEqual(strong("2026-12-27T22:00:00+10:00"), 0);
assert.strictEqual(strong("2026-12-27T22:15:00+10:00"), 0.5);
assert.strictEqual(strong("2026-12-28T02:00:00+10:00"), 1);
assert.strictEqual(strong("2026-12-28T06:45:00+10:00"), 0.5);
assert.strictEqual(strong("2026-12-27T22:15:00+10:00", "2026-12-27T22:10:00+10:00"), 1);
assert.strictEqual(strong("2026-12-28T06:50:00+10:00", "2026-12-28T06:45:00+10:00"), 1);
assert.strictEqual(strong("2026-12-27T12:00:00+10:00", "2026-12-27T11:00:00+10:00"), 1);
console.log("ok:   night light hours");
