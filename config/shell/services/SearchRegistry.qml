pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import "../core"
import "../core/functions/launcherSearch.js" as Rules
import "../core/functions/settingsIndex.js" as Index
import "."

/**
 * What can be found in Settings: its pages (SettingsPages.list), their sections and their
 * rows, read from the code of the pages. The window's own search and the launcher ask here.
 */
Item {
    id: root

    // The title, in English, that the page in front goes to (SettingPage.seek, SearchHandler)
    property string currentSearch: ""
    // Asked for from outside the window: { pageIndex, query }; Settings.qml takes it
    property var pendingJump: null

    // As the code has it, in English; `sections` adds how it is said on the screen
    property var indexed: []
    readonly property var sections: SettingsPages.list.map((p, i) => ({
        pageIndex: i, canonical: p.canonical, section: "", kind: "page", aliases: root.known(p.canonical, []), names: [p.canonical, p.name], words: [p.description ?? ""]
    })).concat(root.indexed.map(s => ({
        pageIndex: s.pageIndex, canonical: s.name, section: s.section, kind: s.isSection ? "section" : "row", aliases: root.known(s.name, s.also),
        names: [s.name, I18nService.tr(s.name)], words: s.words.concat(s.words.map(w => I18nService.tr(w)))
    })))
    function known(name: string, also: var): var { return also.concat(also.map(a => I18nService.tr(a)), Rules.wordsFor(name)); }

    readonly property bool isIndexing: pageFile.at < pageFile.files.length
    Component.onCompleted: pageFile.next()

    FileView {
        id: pageFile
        readonly property var files: [].concat(...SettingsPages.list.map((p, i) => p.files.map(f => ({ file: SettingsPages.dir + f, pageIndex: i }))))
        property int at: 0
        property var found: []

        function next(): void {
            if (at < files.length) path = Quickshell.shellPath(files[at].file);
            else root.indexed = found;
        }
        onLoaded: {
            const pageIndex = files[at].pageIndex;
            for (const f of Index.read(text())) found.push(Object.assign({ pageIndex }, f));
            at++;
            Qt.callLater(next);
        }
        onLoadFailed: error => {
            console.error("[SearchRegistry]", path, FileViewError.toString(error));
            at++;
            Qt.callLater(next);
        }
    }

    function result(s: var): var {
        const page = SettingsPages.list[s.pageIndex];
        return {
            pageIndex: s.pageIndex, title: page.name, icon: page.icon, matchedString: s.kind === "page" ? "" : s.canonical,
            name: s.kind === "page" ? page.name : I18nService.tr(s.canonical),
            where: s.kind === "page" ? (page.description ?? "") : page.name + (s.section ? ` · ${I18nService.tr(s.section)}` : "")
        };
    }
    function unique(list: var): var {
        const seen = new Set();
        return list.filter(s => {
            const key = `${s.pageIndex}|${s.kind === "page" ? "" : s.canonical}`;
            return !seen.has(key) && seen.add(key);
        });
    }

    /** What answers to the words, best first: names, then other words for it, then what it says. */
    function getResultsRanked(query: string): var {
        if (query.trim() === "") return [];
        const find = words => Rules.find(query, root.sections.map(s => ({ names: s.names, words: words(s), s }))).map(r => r.item.s);
        return root.unique(find(s => s.aliases).concat(find(s => s.words))).map(root.result);
    }
    function getAllResults(): var { return root.unique(root.sections).map(root.result); }
}
