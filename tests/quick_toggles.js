// node tests/quick_toggles.js: the tile list rules in core/functions/quickToggles.js
const assert = require("assert"), fs = require("fs"), path = require("path"), vm = require("vm");
const file = path.join(__dirname, "../config/shell/core/functions/quickToggles.js");
const lib = {};
vm.runInNewContext(fs.readFileSync(file, "utf8").replace(/^\.pragma library$/m, ""), lib);
const plain = v => JSON.parse(JSON.stringify(v));
const eq = (a, b) => assert.deepStrictEqual(plain(a), plain(b));
const types = list => plain(list).map(t => t.type);

// never edited: the phone default
eq(lib.migrate(lib.DESKTOP_DEFAULT), lib.PHONE_DEFAULT);
eq(lib.migrate([]), lib.PHONE_DEFAULT);
eq(lib.migrate(undefined), lib.PHONE_DEFAULT);
// running twice changes nothing
eq(lib.migrate(lib.PHONE_DEFAULT), lib.PHONE_DEFAULT);

// edited: order, sizes and removals stay, desktop tools go, phone tiles come
const mine = [{ type: "dnd", size: 2 }, { type: "wifi", size: 1 }, { type: "warp", size: 2 },
    { type: "somethingNew", size: 1 }, { type: "powerProfile", size: 1 }];
const got = lib.migrate(mine);
eq(got.slice(0, 5), [{ type: "dnd", size: 2 }, { type: "wifi", size: 1 }, { type: "mobileData", size: 2 },
    { type: "somethingNew", size: 1 }, { type: "powerProfile", size: 1 }]);
assert(!types(got).includes("warp"));
assert(!types(got).includes("bluetooth"), "a tile the user removed stays removed");
eq(types(got).slice(5), ["hotspot", "airplane", "autoRotate", "flashlight", "batterySaver", "media"]);
eq(lib.migrate(got), got);
eq(mine.length, 5);

// the folded shade: the first two rows in the user's order, never the player
eq(lib.folded(lib.PHONE_DEFAULT, 4, 2).map(c => c.type), ["wifi", "mobileData", "bluetooth", "hotspot"]);
eq(lib.folded([{ type: "media", size: 4 }, { type: "dnd", size: 1 }, { type: "wifi", size: 2 }, { type: "hotspot", size: 2 }], 4, 1)
    .map(c => [c.type, c.row, c.column]), [["dnd", 0, 0], ["wifi", 0, 1]]);
eq(lib.folded([], 4, 2), []);

// packing
const cells = lib.pack([{ type: "a", size: 2 }, { type: "b", size: 1 }, { type: "c", size: 2 }, { type: "d", size: 1 }], 4);
eq(cells.map(c => [c.row, c.column]), [[0, 0], [0, 2], [1, 0], [1, 2]]);
eq(lib.rowCount(cells), 2);
eq(lib.rowCount([]), 0);
const def = lib.pack(lib.PHONE_DEFAULT, 4);
eq(lib.rowCount(def), 6);
eq(def.filter(c => c.type === "media").map(c => [c.size, c.row, c.column]), [[4, 2, 0]]);

// edits
eq(types(lib.move(lib.PHONE_DEFAULT, "dnd", 0)).slice(0, 2), ["dnd", "wifi"]);
eq(types(lib.move(lib.PHONE_DEFAULT, "wifi", 99)).pop(), "wifi");
eq(lib.resize(mine, "dnd")[0].size, 1);
eq(lib.resize([{ type: "media", size: 4 }], "media"), [{ type: "media", size: 2 }]);
eq(lib.resize([{ type: "media", size: 2 }], "media"), [{ type: "media", size: 4 }]);
eq(lib.add([], "media"), [{ type: "media", size: 4 }]);
eq(lib.copy([{ type: "media", size: 1 }, { type: "dnd", size: 4 }]).map(t => t.size), [4, 1]);
eq(types(lib.add(mine, "dnd")), types(mine));
eq(types(lib.remove(mine, "warp")).length, 4);
eq(lib.indexAt(cells, 0, 1), 0);
eq(lib.indexAt(cells, 1, 1), 2);
eq(lib.indexAt(cells, 0, 3), 1);
eq(lib.indexAt(cells, 5, 0), 3);
console.log("ok:   quick settings tile list");
