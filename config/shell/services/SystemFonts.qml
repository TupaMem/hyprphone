pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import "../core"

Singleton {
    id: root

    // The first line of the lists; saved as ""
    readonly property string byDefault: I18nService.tr("Default")
    property var _all: []
    property var _mono: []
    readonly property var all: [root.byDefault].concat(root._all)
    readonly property var mono: [root.byDefault].concat(root._mono)

    // Symbol/icon/emoji font families to hide from the font selectors
    property var excludedFonts: [
        /symbol/i, /emoji/i, /wingding/i, /webding/i, /dingbat/i,
        /awesome/i, /octicons/i, /icomoon/i, /material icons/i, /math/i,
        /^mtx$/i, /^d050000l$/i, /^z003$/i, /^symbola$/i,
        /^zapf dingbats$/i, /^lastresort$/i, /^marlett$/i,
        /^monotype sorts$/i, /^mt extra$/i, /^bookshelf symbol$/i
    ]

    function filterFonts(list) {
        return list.filter(name => !root.excludedFonts.some(rx => rx.test(name)));
    }

    // --- Paths ---
    function cleanPath(p) {
        let s = p.toString();
        if (s.indexOf("file://") === 0) return s.substring(7);
        return s;
    }

    readonly property string cacheDir: cleanPath(Directories.home) + "/.cache/nandoroid"
    readonly property string cachePath: cacheDir + "/fonts.json"

    // --- Cache Builder ---
    function fetchAndCache() {
        // We use jq to convert the lines of text into JSON arrays
        const cmd = `mkdir -p "${cacheDir}" && echo '{"all":'$(fc-list : family | cut -d, -f1 | sort | uniq | jq -R . | jq -s .)',"mono":'$(fc-list :spacing=mono family | cut -d, -f1 | sort | uniq | jq -R . | jq -s .)'}' > "${cachePath}"`;
        Quickshell.execDetached(["sh", "-c", cmd]);
    }

    // --- Cache Loader ---
    FileView {
        id: fontsFile
        path: root.cachePath
        watchChanges: true
        onLoaded: {
            try {
                const data = JSON.parse(text());
                if (data.all && Array.isArray(data.all)) {
                    root._all = root.filterFonts(data.all);
                }
                if (data.mono && Array.isArray(data.mono)) {
                    root._mono = root.filterFonts(data.mono);
                }
            } catch (e) {
                console.error("[SystemFonts] Error parsing fonts.json:", e);
            }
        }
        onFileChanged: reload()
        onLoadFailed: error => {
            if (error == FileViewError.FileNotFound) {
                root.fetchAndCache();
            }
        }
    }

    // Update fonts cache on startup
    Component.onCompleted: {
        root.fetchAndCache();
    }
}
