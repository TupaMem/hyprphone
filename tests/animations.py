#!/usr/bin/env python3
"""An animation without an end says when it runs.

One that always runs wakes the shell for every frame, with the screen dark too, wherever it is and
whether or not anybody sees it, and makes a visible window draw itself all the time.
"""
import glob, os, re, sys

SHELL = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "config", "shell")


def block(text, at):
    """The body of the object that `at` is in, without the objects inside it."""
    depth, start = 0, at
    while depth >= 0:
        start -= 1
        depth += {"}": 1, "{": -1}.get(text[start], 0)
    out, depth, i = "", 0, start + 1
    while depth >= 0:
        depth += {"{": 1, "}": -1}.get(text[i], 0)
        if depth == 0:
            out += text[i]
        i += 1
    return out


bad = seen = 0
for path in glob.glob(os.path.join(SHELL, "**", "*.qml"), recursive=True):
    text = re.sub(r"//[^\n]*", "", open(path, encoding="utf-8").read())
    for m in re.finditer(r"loops:\s*(Animation\.Infinite|-1)", text):
        seen += 1
        if not re.search(r"\brunning:", block(text, m.start())):
            print(f"FAIL: {os.path.relpath(path, SHELL)}:{text.count(chr(10), 0, m.start()) + 1}: endless, and no `running`")
            bad += 1
if not bad:
    print(f"ok:   {seen} endless animations say when they run")
sys.exit(bad > 0)
