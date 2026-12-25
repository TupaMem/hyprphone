#!/usr/bin/env python3
"""Brackets that do not match in QML files: a line left over from a merge keeps the whole
shell from loading, and qmlformat, which would find it, is often not installed."""
import re, sys

# strings, comments and regular expressions hold brackets of their own
SKIP = re.compile(r'''`(?:\\.|[^`\\])*`|//[^\n]*|/\*.*?\*/|"(?:\\.|[^"\\\n])*"|'(?:\\.|[^'\\\n])*'|(?<=[(,=:&|?!])(\s*)/(?:\\.|\[(?:\\.|[^\]\\\n])*\]|[^/\\\n\[])+/[a-z]*''', re.S)
PAIR = {")": "(", "]": "[", "}": "{"}


def blank(m):
    return re.sub(r"[^\n]", " ", m.group(0))


def problem(text):
    text = SKIP.sub(blank, text)
    open_ = []
    for n, line in enumerate(text.split("\n"), 1):
        for c in line:
            if c in "([{":
                open_.append((c, n))
            elif c in PAIR:
                if not open_ or open_.pop()[0] != PAIR[c]:
                    return "line %d: %s closes nothing" % (n, c)
    return "line %d: %s is never closed" % (open_[-1][1], open_[-1][0]) if open_ else None


bad = [(f, p) for f in sys.argv[1:] for p in [problem(open(f, encoding="utf-8").read())] if p]
for f, p in bad:
    print("%s: %s" % (f, p))
sys.exit(1 if bad else 0)
