// node tests/launcher_search.js: the search and dock rules in core/functions/launcherSearch.js
const assert = require("assert"), fs = require("fs"), path = require("path"), vm = require("vm");
const shell = path.join(__dirname, "../config/shell");
const lib = {};
vm.runInNewContext(fs.readFileSync(path.join(shell, "core/functions/launcherSearch.js"), "utf8").replace(/^\.pragma library$/m, ""), lib);
const eq = (a, b) => assert.deepStrictEqual(JSON.parse(JSON.stringify(a)), b);

// words
assert(lib.score("wifi", "Wi-Fi") === lib.EXACT);
assert(lib.score("wi", "Wi-Fi") === lib.STARTS);
assert(lib.score("save", "Battery saver") === lib.WORD);
assert(lib.score("saver batt", "Battery saver") === lib.WORD);
assert(lib.score("brigthness", "Brightness") === lib.TYPO, "two letters swapped");
assert(lib.score("blutooth", "Bluetooth") === lib.TYPO, "a letter missing");
assert(lib.score("тёмная", "темная тема") === lib.STARTS);
for (const [q, t] of [["wifi", "Widgets for fishing"], ["ttery", "Battery saver"], ["lamp", "Dark"], ["", "Dock"], ["dock", ""], ["...", ""]])
    assert.strictEqual(lib.score(q, t), 0, `${q} / ${t}`);

// a name goes before another word for something else
const items = ["Battery saver", "Power menu", "Wi-Fi", "Network"].map(n => ({ names: [n], words: lib.wordsFor(n) }));
const found = q => lib.find(q, items).map(r => r.item.names[0]);
eq(found("power"), ["Power menu", "Battery saver"]);
eq(found("wifi"), ["Wi-Fi", "Network"]);
eq(found("интернет"), ["Wi-Fi", "Network"]);
eq(found("reboot"), ["Power menu"]);
eq(found("перезагр"), ["Power menu"]);
eq(found("zzz"), []);
eq(lib.find("wall", ["Wallpaper Slideshow", "Wallpaper"].map(n => ({ names: [n], words: [] }))).map(r => r.item.names[0]), ["Wallpaper", "Wallpaper Slideshow"]);

// words are kept for names that exist
const qml = ["services", "panels/Settings/pages"].map(d => fs.readdirSync(path.join(shell, d), { recursive: true })
    .filter(f => f.endsWith(".qml")).map(f => fs.readFileSync(path.join(shell, d, f), "utf8")).join("\n")).join("\n");
for (const name of Object.keys(lib.WORDS)) assert(qml.includes(`"${name}"`), `no "${name}" in the shell`);

// levels
eq(lib.level("volume 40"), { what: "volume", percent: 40 });
eq(lib.level("Яркость 70%"), { what: "brightness", percent: 70 });
for (const q of ["volume", "volume 140", "vol x", "40"]) assert.strictEqual(lib.level(q), null);

// the dock's first apps
const app = (id, ...categories) => ({ id, name: id, categories });
eq(lib.dockApps([]), []);
eq(lib.dockApps([app("kitty", "TerminalEmulator"), app("org.kde.dolphin", "FileManager"), app("htop", "System")]), ["org.kde.dolphin", "kitty"]);
eq(lib.dockApps([app("foot", "TerminalEmulator"), app("footclient", "TerminalEmulator"), app("firefox", "WebBrowser"),
    app("aBrowser", "WebBrowser"), app("org.gnome.Calls", "Telephony"), app("someChat", "InstantMessaging")]),
    ["org.gnome.Calls", "someChat", "firefox", "foot"]);
// one app for one place only
eq(lib.dockApps([app("all", "Telephony", "InstantMessaging")]), ["all"]);

// moving pins; "gone" is not installed
eq(lib.movePin(["a", "gone", "b"], ["a", "b"], "a", 1), ["gone", "b", "a"]);
eq(lib.movePin(["a", "gone", "b"], ["a", "b"], "b", -1), ["b", "a", "gone"]);
assert.strictEqual(lib.movePin(["a", "b"], ["a", "b"], "a", -1), null);
assert.strictEqual(lib.movePin(["a", "b"], ["a", "b"], "b", 1), null);
assert.strictEqual(lib.movePin(["a"], ["a"], "x", 1), null);
console.log("ok:   launcher search and dock rules");
