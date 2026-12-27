#!/bin/sh
# tests/settings_pages.sh: every page and search file named in services/SettingsPages.qml
# exists, and a page folder's qmldir names its files, no more and no less.
cd "$(dirname "$0")/../config/shell" || exit 1
bad=0
T="$(mktemp)"; trap 'rm -f "$T"' EXIT
pages=panels/Settings/pages
sed -n 's/.*component: "\([^"]*\)".*/\1/p' services/SettingsPages.qml | while read -r f; do [ -f "$pages/$f" ] || echo "FAIL: page $f"; done > "$T"
# files: ["A/B.qml", ...] or ["B", ...].map(f => `A/${f}.qml`)
python3 - "$pages" services/SettingsPages.qml >> "$T" <<'PY'
import os, re, sys
pages, text = sys.argv[1], open(sys.argv[2]).read()
for names, folder in re.findall(r'files: \[([^\]]*)\](?:\.map\(f => `([^$]*)\$\{f\}\.qml`\))?', text):
    for n in re.findall(r'"([^"]+)"', names):
        path = os.path.join(pages, f"{folder}{n}.qml" if folder else n)
        if not os.path.isfile(path): print("FAIL: search file", path)
for d in sorted(os.listdir(pages)):
    q = os.path.join(pages, d, "qmldir")
    own = sorted(f for f in os.listdir(os.path.join(pages, d)) if f.endswith(".qml"))
    # Quickshell finds the files beside a page only through a qmldir: a Loader opens the pages
    if len(own) > 1:
        named = open(q).read() if os.path.isfile(q) else ""
        for f in own:
            if f" {f}" not in named: print("FAIL:", q, "does not name", f)
    if not os.path.isfile(q): continue
    for f in re.findall(r'(\S+\.qml)', open(q).read()):
        if not os.path.isfile(os.path.join(pages, d, f)): print("FAIL:", q, "names", f)
PY
[ -s "$T" ] && { cat "$T"; bad=1; }
[ "$bad" = 0 ] && echo "ok:   settings pages"
exit $bad
