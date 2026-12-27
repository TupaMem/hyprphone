.pragma library

// What there is on a page of Settings, read from the page's own code, so that the search
// needs no list kept by hand. No QML in here: tests/settings_index.js runs it with node.
//
// A row or a section is found by its title: `SwitchRow { symbol: "…"; title: I18nService.tr("…")`,
// with nothing in braces before the title. `also: ["…"]` after it gives other words for it.
// Pages that are not made of rows say SearchHandler { searchString: "…"; aliases: ["…"] }.

var TR = /\btr\(\s*"((?:[^"\\]|\\.)*)"/g;

// all the matches (QML's JavaScript has no matchAll)
function all(re, text) {
    const out = [];
    re.lastIndex = 0;
    for (let m = re.exec(text); m !== null; m = re.exec(text)) out.push(m);
    return out;
}
function strings(list) { return all(/"((?:[^"\\]|\\.)*)"/g, list).map(m => m[1]); }

/** [{ name, section, section_: is it one, also: [other names], words: [what else it says] }] */
function read(qml) {
    const code = qml.replace(/^\s*\/\/.*$/gm, "").replace(/\/\*(?!tr\*\/)[\s\S]*?\*\//g, "");
    const mark = /(\w+)\s*\{([^{}]*?)\btitle:\s*I18nService\.tr\("((?:[^"\\]|\\.)*)"\)|SearchHandler\s*\{([^}]*)\}|\balso:\s*\[([^\]]*)\]/g;
    const found = [];
    let section = "", last = null, from = 0, rows = false;
    const close = to => { if (last) for (const m of all(TR, code.slice(from, to))) if (m[1] !== last.name) last.words.push(m[1]); };
    for (const m of all(mark, code)) {
        if (m[5] !== undefined) { if (last) last.also.push(...strings(m[5])); continue; }
        close(m.index);
        from = m.index + m[0].length;
        if (m[4] !== undefined) {
            const name = m[4].match(/searchString:\s*"([^"]*)"/), also = m[4].match(/aliases:\s*\[([^\]]*)\]/);
            last = name ? { name: name[1], section, isSection: true, also: also ? strings(also[1]) : [], words: [] } : null;
        } else if (m[1] === "SettingPage") {
            last = null;
        } else {
            const isSection = m[1] === "SettingSection";
            if (isSection) section = m[3];
            else rows = true;
            last = { name: m[3], section: isSection ? "" : section, isSection, also: [], words: [] };
        }
        if (last) found.push(last);
    }
    close(code.length);
    // what the lines of a section say belongs to the lines
    for (const f of found) if (rows && f.isSection) f.words = [];
    return found;
}
