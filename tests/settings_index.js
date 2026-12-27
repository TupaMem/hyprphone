// node tests/settings_index.js: what the search of Settings reads from the pages' code
const assert = require("assert"), fs = require("fs"), path = require("path"), vm = require("vm");
const shell = path.join(__dirname, "../config/shell"), lib = {};
vm.runInNewContext(fs.readFileSync(path.join(shell, "core/functions/settingsIndex.js"), "utf8").replace(/^\.pragma library$/m, ""), lib);
const read = qml => JSON.parse(JSON.stringify(lib.read(qml)));

const page = `SettingPage {
    title: I18nService.tr("Page")
    // SwitchRow { title: I18nService.tr("Gone") }
    SettingSection {
        symbol: "a"
        title: I18nService.tr("Dock")
        also: ["Taskbar"]
        SwitchRow { symbol: "b"; title: I18nService.tr("Show"); note: I18nService.tr("Why"); onFlip: { x() } }
        ChoiceRow {
            title: I18nService.tr("Kind")
            also: ["Sort", "Type"]
            choices: [{ value: 1, text: I18nService.tr("One") }]
        }
    }
}`;
assert.deepStrictEqual(read(page), [
    { name: "Dock", section: "", isSection: true, also: ["Taskbar"], words: [] },
    { name: "Show", section: "Dock", isSection: false, also: [], words: ["Why"] },
    { name: "Kind", section: "Dock", isSection: false, also: ["Sort", "Type"], words: ["One"] }
]);
assert.deepStrictEqual(read(`Item { SearchHandler { searchString: "Update"; aliases: ["New"] } StyledText { text: I18nService.tr("Look") } }`),
    [{ name: "Update", section: "", isSection: true, also: ["New"], words: ["Look"] }]);

// every page can be found, and a title that the index cannot read is not left behind
const pages = path.join(shell, "panels/Settings/pages");
let rows = 0;
for (const f of fs.readdirSync(pages, { recursive: true }).filter(f => f.endsWith(".qml") && !f.startsWith("About"))) {
    const code = fs.readFileSync(path.join(pages, f), "utf8"), found = read(code);
    rows += found.length;
    const own = code.match(/SettingPage \{[^{}]*?\btitle: I18nService\.tr\("([^"]+)"\)/)?.[1]; // in the header, found as the page
    const titles = Array.from(code.matchAll(/^\s*title: I18nService\.tr\("([^"]+)"\)$/gm), m => m[1]);
    for (const t of titles) assert(t === own || found.some(x => x.name === t), `${f}: "${t}" is not found by the search`);
}
assert(rows > 150, `only ${rows} rows`);
console.log(`ok:   settings search index (${rows} rows and sections)`);
