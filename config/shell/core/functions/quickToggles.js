.pragma library

// The quick settings' tile list as plain data: default layout, packing into rows, edits,
// and the move from the desktop list. No QML in here, so tests/quick_toggles.js runs it
// with node.
//
// A list is what config.json holds: [{ type, size }], size being the columns it takes.

var COLUMNS = 4;
var LAYOUT_VERSION = 2;

// widths a tile can have, its usual one first
var SIZES = { media: [4, 2] };
function sizes(type) { return SIZES[type] || [1, 2]; }
function validSize(type, size) { return sizes(type).indexOf(size) >= 0 ? size : sizes(type)[0]; }

var PHONE_DEFAULT = [
    { type: "wifi", size: 2 },
    { type: "mobileData", size: 2 },
    { type: "bluetooth", size: 2 },
    { type: "hotspot", size: 2 },
    { type: "media", size: 4 },
    { type: "airplane", size: 1 },
    { type: "autoRotate", size: 1 },
    { type: "flashlight", size: 1 },
    { type: "dnd", size: 1 },
    { type: "batterySaver", size: 1 },
    { type: "darkMode", size: 1 },
    { type: "nightLight", size: 1 },
    { type: "caffeine", size: 1 },
    { type: "screenSnip", size: 1 },
    { type: "screenRecord", size: 1 }
];

// what the shell shipped before layout version 2
var DESKTOP_DEFAULT = [
    { type: "wifi", size: 2 }, { type: "bluetooth", size: 2 },
    { type: "dnd", size: 1 }, { type: "darkMode", size: 1 }, { type: "caffeine", size: 1 },
    { type: "nightLight", size: 1 }, { type: "colorPicker", size: 1 }, { type: "screenSnip", size: 1 },
    { type: "gameMode", size: 1 }, { type: "screenRecord", size: 1 }, { type: "musicRecognition", size: 1 },
    { type: "easyEffects", size: 1 }, { type: "conservationMode", size: 1 }, { type: "warp", size: 2 },
    { type: "audioOutput", size: 1 }, { type: "audioInput", size: 1 }, { type: "powerProfile", size: 2 }
];

// desktop tools: out of the list, still offered under "Available" in edit mode
var DESKTOP_ONLY = ["colorPicker", "easyEffects", "warp", "gameMode", "conservationMode"];
// new on the phone
var PHONE_NEW = ["mobileData", "hotspot", "airplane", "autoRotate", "flashlight", "batterySaver", "media"];

function copy(list) {
    var out = [];
    for (var i = 0; i < (list ? list.length : 0); i++) {
        var t = list[i];
        if (t && t.type) out.push({ type: t.type, size: validSize(t.type, t.size) });
    }
    return out;
}

function same(a, b) {
    a = copy(a); b = copy(b);
    return a.length === b.length && a.every(function (t, i) { return t.type === b[i].type && t.size === b[i].size; });
}

function indexOf(list, type) {
    for (var i = 0; i < list.length; i++) if (list[i].type === type) return i;
    return -1;
}

// The list for layout version 2. Somebody who never edited the tiles gets the phone's
// default; an edited list keeps its order, sizes and removals, loses the desktop tools
// and gets the new phone tiles.
function migrate(list) {
    var old = copy(list);
    if (old.length === 0 || same(old, DESKTOP_DEFAULT) || same(old, PHONE_DEFAULT)) return copy(PHONE_DEFAULT);
    var out = old.filter(function (t) { return DESKTOP_ONLY.indexOf(t.type) < 0; });
    PHONE_NEW.forEach(function (type) {
        if (indexOf(out, type) >= 0) return;
        var tile = { type: type, size: PHONE_DEFAULT[indexOf(PHONE_DEFAULT, type)].size };
        // mobile data belongs next to Wi-Fi, the rest goes to the end
        var wifi = indexOf(out, "wifi");
        if (type === "mobileData" && wifi >= 0) out.splice(wifi + 1, 0, tile);
        else out.push(tile);
    });
    return out;
}

// [{ type, size, index, row, column }]: rows fill from the left, a tile that does not fit
// starts the next row
function pack(list, columns) {
    var row = 0, column = 0;
    return copy(list).map(function (t, i) {
        var size = Math.min(t.size, columns);
        if (column + size > columns) { row++; column = 0; }
        var cell = { type: t.type, size: size, index: i, row: row, column: column };
        column += size;
        return cell;
    });
}

// The first `rows` rows of the list, for the folded shade. Without the player: the
// notifications below have one of their own.
function folded(list, columns, rows) {
    return pack(copy(list).filter(function (t) { return t.type !== "media"; }), columns)
        .filter(function (c) { return c.row < rows; });
}

// every tile one column wide, whatever its usual size: the ones that can be added
function packSmall(types, columns) {
    return types.map(function (type, i) {
        return { type: type, size: 1, index: i, row: Math.floor(i / columns), column: i % columns };
    });
}

function rowCount(cells) { return cells.length ? cells[cells.length - 1].row + 1 : 0; }

function add(list, type) {
    var out = copy(list);
    if (indexOf(out, type) < 0) out.push({ type: type, size: sizes(type)[0] });
    return out;
}

function remove(list, type) { return copy(list).filter(function (t) { return t.type !== type; }); }

function nextSize(type, size) {
    var all = sizes(type);
    return all[(all.indexOf(size) + 1) % all.length];
}

function resize(list, type) {
    return copy(list).map(function (t) {
        return t.type === type ? { type: t.type, size: nextSize(t.type, t.size) } : t;
    });
}

function move(list, type, to) {
    var out = copy(list), from = indexOf(out, type);
    if (from < 0) return out;
    var tile = out.splice(from, 1)[0];
    out.splice(Math.max(0, Math.min(to, out.length)), 0, tile);
    return out;
}

// where a tile dropped at (row, column) goes: the index of the tile under that cell
function indexAt(cells, row, column) {
    for (var i = 0; i < cells.length; i++) {
        var c = cells[i];
        if (c.row === row && column >= c.column && column < c.column + c.size) return c.index;
    }
    // past the end of a row: after that row's last tile
    var last = -1;
    cells.forEach(function (c) { if (c.row <= row) last = c.index; });
    return last < 0 ? 0 : last;
}
