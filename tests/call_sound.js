// node tests/call_sound.js: CallSound.qml reads Eidolon's file of the call that is on, and asks
// for a volume once for each step
const assert = require("assert"), fs = require("fs"), path = require("path");
const service = name => fs.readFileSync(path.join(__dirname, `../config/shell/services/${name}.qml`), "utf8");
const qml = service("CallSound");
const body = name => qml.match(new RegExp(`function ${name}\\([^)]*\\): void \\{\\n([\\s\\S]*?)\\n    \\}\\n`))[1];
let moves = 0;
const root = { active: false, route: "", moved() { moves++; }, _asked: 0, get level() { return this._asked > 0 ? this._asked : this.volume; } };
const read = (text, running = false) => new Function("root", "text", "teller", body("read"))(root, text, { running });
const told = [];
const set = (v, running = false) => new Function("root", "v", "teller", "_tell", body("setVolume"))(root, v, { running }, () => told.push(root._asked));

read(JSON.stringify({ route: "speaker", routes: ["earpiece", "speaker"], volume: 6, steps: 9, muted: false, error: "" }));
assert.deepEqual([root.active, root.route, root.volume, root.steps, root.level], [true, "speaker", 6, 9, 6]);
set(0.67); assert.deepEqual(told, []);          // the same step
set(1); assert.deepEqual([told, root.level], [[9], 9]);
set(0.5, true); assert.deepEqual([told, root.level], [[9], 5]); // the last one waits for the first
assert.equal(moves, 0);
read('{"route": "speaker", "volume": 9, "steps": 9}', true); assert.deepEqual([root.volume, root.level, moves], [9, 5, 1]); // and is not lost
read('{"route": "speaker", "volume": 5, "steps": 9}'); assert.deepEqual([root.level, moves], [5, 2]);
read('{"route": "earpiece", "volume": 7, "steps": 9}'); assert.deepEqual([root.level, moves], [7, 2]);
set(0); assert.equal(root.level, 1);
for (const none of ["", "{", "null", "3", "{}"]) {
    read(none);
    assert.deepEqual([root.active, root.route, root._asked], [false, "", 0], none);
}
set(1); assert.deepEqual(told, [9, 1]);          // no call, nobody to tell

// the screen goes dark only for a call at the ear, or where nobody says where it is
const wanted = service("EarSensor").match(/readonly property bool wanted: (.*)/)[1];
const dark = (talking, route) => new Function("PhoneConfig", "MobileNetwork", "CallSound", `return ${wanted}`)({ enabled: true }, { talking }, { route });
assert.deepEqual([dark(true, ""), dark(true, "earpiece"), dark(true, "speaker"), dark(true, "headset"), dark(false, "earpiece")], [true, true, false, false, false]);
console.log("ok:   sound of a call");
