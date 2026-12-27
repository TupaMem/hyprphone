#!/usr/bin/env python3
"""What the shell's languages lack.

A text on the screen is written in English in the code, as I18nService.tr("..."), .trn("one",
"many", n) or, when it goes through tr() later on, with /*tr*/ in front (of a text or of a list
of texts). Every such text has to be in en_US.json and in the languages
of COMPLETE; the others fall back to English.

    tests/i18n.py            what is missing, exit 1 when something is
    tests/i18n.py --list     the texts found in the code, with a file for each
    tests/i18n.py --plain    texts in the code that look forgotten: a hint, not a test
"""
import glob, json, os, re, sys

SHELL = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "config", "shell")
COMPLETE = ["en_US", "ru_RU"]
FORMS = {"en": 2, "ru": 3}  # core/functions/plural.js

# wttr.in says the weather in these words (services/Weather.qml, h.weatherDesc)
FROM_OUTSIDE = """Sunny|Partly cloudy|Cloudy|Overcast|Mist|Fog|Freezing fog|Patchy rain nearby|Patchy snow nearby
|Patchy sleet nearby|Patchy freezing drizzle nearby|Thundery outbreaks possible|Blowing snow|Blizzard|Patchy light drizzle
|Light drizzle|Freezing drizzle|Heavy freezing drizzle|Patchy light rain|Light rain|Moderate rain at times|Moderate rain
|Heavy rain at times|Heavy rain|Light freezing rain|Moderate or heavy freezing rain|Light sleet|Moderate or heavy sleet
|Patchy light snow|Light snow|Patchy moderate snow|Moderate snow|Patchy heavy snow|Heavy snow|Ice pellets|Light rain shower
|Moderate or heavy rain shower|Torrential rain shower|Light sleet showers|Moderate or heavy sleet showers|Light snow showers
|Moderate or heavy snow showers|Light showers of ice pellets|Moderate or heavy showers of ice pellets
|Patchy light rain with thunder|Moderate or heavy rain with thunder|Patchy light snow with thunder
|Moderate or heavy snow with thunder""".replace("\n", "").split("|")

STRING = r'''"(?:[^"\\\n]|\\.)*"|'(?:[^'\\\n]|\\.)*'|`[^`$]*`'''
EMPTY = '""'
COMMENT = re.compile(r"(%s)|//[^\n]*|/\*(?!tr\*/).*?\*/" % STRING, re.S)


def text(literal):
    return re.sub(r"\\(u[0-9a-fA-F]{4}|.)", lambda m: chr(int(m[1][1:], 16)) if m[1][0] == "u" and len(m[1]) == 5
                  else {"n": "\n", "t": "\t"}.get(m[1], m[1]), literal[1:-1])


def scan():
    """({text: file}, {the "many" text of a trn: file}, [(file, line, literal)] outside tr)"""
    said, counted, plain = {k: "wttr.in" for k in FROM_OUTSIDE}, {}, []
    for path in sorted(glob.glob(os.path.join(SHELL, "**", "*"), recursive=True)):
        if not path.endswith((".qml", ".js")): continue
        name = os.path.relpath(path, SHELL)
        code = COMMENT.sub(lambda m: m[1] if m[1] else re.sub(r"[^\n]", " ", m[0]), open(path, encoding="utf-8").read())
        taken = set()
        def take(m, group, into=said):
            taken.add(m.start(group))
            if m[group] != EMPTY: into.setdefault(text(m[group]), name)
        for m in re.finditer(r"\btr\(\s*(%s)" % STRING, code): take(m, 1)
        for m in re.finditer(r"/\*tr\*/\s*(%s)" % STRING, code): take(m, 1)
        for m in re.finditer(r"/\*tr\*/\s*\[([^\]]*)\]", code):
            for s in re.finditer(STRING, m[1]):
                taken.add(m.start(1) + s.start())
                said.setdefault(text(s[0]), name)
        # names of the sections of Settings, shown by the search
        for m in re.finditer(r"searchString:\s*(%s)" % STRING, code): take(m, 1)
        for m in re.finditer(r"\[(\"[A-Z][^\"]*\"), \[[^\]]*\]\]", code) if "searchEntries" in code else []: take(m, 1)
        for m in re.finditer(r"\btrn\(\s*(%s),\s*(%s)" % (STRING, STRING), code):
            taken.add(m.start(1)); take(m, 2, counted)
        for m in re.finditer(STRING, code):
            if m.start() not in taken: plain.append((name, code.count("\n", 0, m.start()) + 1, m[0]))
    # what each part is for, on the page of the dependency check
    def described(node):
        if isinstance(node, list): [described(n) for n in node]
        elif "description" in node: said.setdefault(node["description"], "data/dependencies.json")
        else: [described(n) for n in node.values()]
    described(json.load(open(os.path.join(SHELL, "data", "dependencies.json"), encoding="utf-8")))
    # scripts/i18n.sh
    for path in sorted(glob.glob(os.path.join(SHELL, "scripts", "**", "*.sh"), recursive=True)):
        for m in re.finditer(r'\$\(t ("[^"]*")\)', open(path, encoding="utf-8").read()): said.setdefault(text(m[1]), os.path.relpath(path, SHELL))
    return said, counted, plain


def marks(s): return sorted(re.findall(r"%\d", s))


def main():
    said, counted, plain = scan()
    if "--list" in sys.argv:
        for k in sorted(said | counted): print(f"{(said | counted)[k]}\t{json.dumps(k, ensure_ascii=False)}")
        return 0
    if "--plain" in sys.argv:
        for name, line, s in plain:
            t = text(s)
            if re.search(r"\b[A-Z][a-z]+ [a-z]|[a-z]{2} [a-z]{2}", t) and not re.search(r"[/$|{}=<>\[\]]|--|&&", t): print(f"{name}:{line}: {s}")
        return 0
    bad = 0
    for code in COMPLETE:
        table = json.load(open(os.path.join(SHELL, "translations", code + ".json"), encoding="utf-8"))
        for k, name in sorted((said | counted).items()):
            v = table.get(k)
            want = FORMS[code[:2]] if k in counted else None
            if v is None: wrong = "missing"
            elif want and (not isinstance(v, list) or len(v) != want): wrong = f"needs a list of {want} forms"
            elif any(marks(f) != marks(k) for f in (v if isinstance(v, list) else [v])): wrong = "%1, %2 do not match"
            elif not all(v): wrong = "empty"
            else: continue
            bad += 1
            print(f"{code}: {wrong}: {json.dumps(k, ensure_ascii=False)} ({name})")
    print(f"{'FAIL' if bad else 'ok:  '} translations: {len(said) + len(counted)} texts, {', '.join(COMPLETE)}" + (f", {bad} wrong" if bad else ""))
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())
