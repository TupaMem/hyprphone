// node tests/tasks.js: the tasks of Recents, core/functions/tasks.js
const assert = require("assert"), fs = require("fs"), path = require("path"), vm = require("vm");
const lib = {};
vm.runInNewContext(fs.readFileSync(path.join(__dirname, "../config/shell/core/functions/tasks.js"), "utf8").replace(/^\.pragma library$/m, ""), lib);
const same = (a, b, why) => assert.deepStrictEqual(JSON.parse(JSON.stringify(a)), b, why);

// a story: each step is the desktops as they are then, and the keys they should have
function story(...steps) {
    let last = { at: {}, of: {} };
    for (const [groups, keys, why] of steps) {
        last = lib.names(groups, last);
        same(last.at, keys, why);
    }
}
story(
    [{ 1: ["b"], 2: ["c", "d"] }, { 1: "b", 2: "c" }],
    [{ 1: ["b"], 2: ["d"] }, { 1: "b", 2: "c" }, "the window that gave the key is closed"],
    [{ 1: ["b", "a"], 2: ["d"] }, { 1: "b", 2: "c" }, "a window with a lower address joins"],
    [{ 1: ["a", "b"], "special:min-1": ["d"] }, { 1: "b", "special:min-1": "c" }, "put away"],
    [{ 1: ["d"], "special:min-2": ["a", "b"] }, { 1: "c", "special:min-2": "b" }, "brought back in place of the other"],
    [{ 1: ["d", "c"], "special:min-2": ["a", "b"] }, { 1: "c", "special:min-2": "b" }, "a new window at a closed one's address"]);
story(
    [{ 1: ["a"], 2: ["b"] }, { 1: "a", 2: "b" }],
    [{ 1: ["a", "b"] }, { 1: "a" }, "moved beside"],
    [{ 1: ["a"], 3: ["b"] }, { 1: "a", 3: "b" }, "and away again"]);
story(
    [{ 1: ["b"], 2: ["a"] }, { 1: "b", 2: "a" }],
    [{ 1: ["a", "b"] }, { 1: "b" }, "the desktop keeps its key"]);
story(
    [{ 3: ["a"], "special:min-1": ["x", "y"] }, { 3: "a", "special:min-1": "x" }],
    [{ 3: ["a", "x"], "special:min-1": ["y"] }, { 3: "a", "special:min-1": "y" }, "read half way through a change of tasks"],
    [{ 3: ["x", "y"], "special:min-2": ["a"] }, { 3: "y", "special:min-2": "a" }, "and after it"]);
story(
    [{ 1: ["a", "b", "c"] }, { 1: "a" }],
    [{ 1: ["b", "c"] }, { 1: "a" }],
    [{ 1: ["b"], 2: ["c"] }, { 1: "a", 2: "c" }, "never one key twice"]);

const w = (address, cls, floating, at, size, focus) => ({ address, class: cls, floating: !!floating, at, size, focusHistoryID: focus ?? 0 });
const card = [w("a", "firefox"), w("b", "foot"), w("c", "firefox", true), w("d", "org.quickshell", true), w("e", "foot")];
same(lib.together(card, "a"), ["a", "c"]);
same(lib.together(card, "c"), ["a", "c"], "a dialog goes with its app");
same(lib.together(card, "b"), ["b"]);
same(lib.together(card, "e"), ["e"], "two terminals are two windows");
same(lib.together(card, "d"), ["d"], "Settings floats, but is an app");
same(lib.together(card, "z"), []);

same(lib.nextTo([w("a", "x", false, [4, 51], [472, 1000], 1)]), { x: 4, y: 551, w: 472, h: 500 });
same(lib.nextTo([w("a", "x", false, [4, 51], [472, 498], 1), w("b", "y", false, [4, 552], [472, 400], 0)]), { x: 240, y: 552, w: 236, h: 400 });
assert.strictEqual(lib.nextTo([w("a", "x", true, [0, 0], [10, 10])]), null);
console.log("ok:   tasks");
