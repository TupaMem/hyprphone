#!/usr/bin/env python3
"""Stands in for Hyprland's IPC on top of sway, for the cloud render only.

Hyprland needs a GPU; the render runs under sway. The shell and touch-shell talk to Hyprland
over two sockets, so this answers there from sway's window tree and turns the few dispatches
they use into sway commands. What it cannot stand in for is Hyprland itself: its input,
its animations, its window capture, its Lua config.

  fake_hypr.py serve      the sockets, in $XDG_RUNTIME_DIR/hypr/$HYPRLAND_INSTANCE_SIGNATURE
  fake_hypr.py pictures   a PNG of every window on every desktop, for WindowPicture's stand-in
  fake_hypr.py home       every window back where it was when the pictures were taken
  (called as hyprctl)     the same requests from the command line

A special workspace is a sway workspace of that name that is never shown. A window that is
closed goes to one too (CLOSED) and is no longer listed, so the next film can have it back.
"""
import json, os, re, socket, subprocess, sys, threading, time, zlib

RUN = os.environ.get("XDG_RUNTIME_DIR", "/run/user/1000")
SIG = os.environ.get("HYPRLAND_INSTANCE_SIGNATURE", "render")
DIR = os.path.join(RUN, "hypr", SIG)
PICTURES = "/tmp/pictures"
CLOSED = "special:closed"
recent = []  # window ids, the one focused last in front


def desktop(ws):
    """Hyprland's id for a sway workspace: its number, or a negative one for a special."""
    return ws["num"] if ws.get("num", -1) > 0 else -99 - zlib.crc32(ws["name"].encode()) % 100000


def sway(*args):
    out = subprocess.run(["swaymsg", "-r", *args], capture_output=True, text=True).stdout
    try:
        return json.loads(out)
    except ValueError:
        return None


def windows():
    found, focus = [], []

    def walk(node, ws):
        if node["type"] == "workspace":
            ws = node
        if node.get("pid") and node["type"] in ("con", "floating_con") and ws and ws["name"] not in ("__i3_scratch", CLOSED):
            r, g = node["rect"], node.get("window_rect", {})
            found.append({
                "address": "0x%x" % node["id"], "mapped": True, "hidden": False,
                "at": [r["x"], r["y"]], "size": [r["width"], r["height"]],
                "workspace": {"id": desktop(ws), "name": ws["name"]}, "floating": node["type"] == "floating_con", "monitor": 0,
                "class": node.get("app_id") or "", "title": node.get("name") or "", "initialClass": node.get("app_id") or "",
                "initialTitle": node.get("name") or "", "pid": node["pid"], "xwayland": False, "pinned": False,
                "fullscreen": 0, "fullscreenClient": 0, "grouped": [], "tags": [], "swallowing": "0x0", "focusHistoryID": recent.index(node["id"]) if node["id"] in recent else 50,
            })
            if node["focused"]:
                focus.append(found[-1])
        for child in node.get("nodes", []) + node.get("floating_nodes", []):
            walk(child, ws)

    walk(sway("-t", "get_tree"), None)
    return found, (focus or [None])[0]


def desktops():
    wins, _ = windows()
    out = []
    for w in sway("-t", "get_workspaces"):
        if w["name"] == CLOSED:
            continue
        mine = [x for x in wins if x["workspace"]["name"] == w["name"]]
        out.append({"id": desktop(w), "name": w["name"], "monitor": w["output"], "monitorID": 0, "windows": len(mine), "hasfullscreen": False,
                    "lastwindow": mine[0]["address"] if mine else "0x0", "lastwindowtitle": "", "ispersistent": False, "active": w["focused"]})
    return out


def active():
    return next((d for d in desktops() if d["active"]), {"id": 1, "name": "1", "windows": 0})


def monitors():
    o = next(o for o in sway("-t", "get_outputs") if o["active"])
    a = active()
    return [{"id": 0, "name": o["name"], "description": "", "make": "", "model": "", "serial": "", "width": o["current_mode"]["width"],
             "height": o["current_mode"]["height"], "refreshRate": 60.0, "x": 0, "y": 0, "activeWorkspace": {"id": a["id"], "name": a["name"]},
             "specialWorkspace": {"id": 0, "name": ""}, "reserved": [0, 0, 0, 0], "scale": o["scale"], "transform": 0, "focused": True, "dpmsStatus": True}]


def dispatch(cmd):
    con = lambda m: "[con_id=%d]" % int(m.group(1), 16)
    m = re.search(r'workspace = "([\w:.-]+)"', cmd) or re.match(r"workspace (\d+)$", cmd)
    win = re.search(r'window = "address:0x([0-9a-f]+)"', cmd)
    if "dsp.window.move" in cmd and m:
        c = (con(win) + " " if win else "") + "move container to workspace \"%s\"" % m.group(1)
        sway(c)
        if "follow = false" not in cmd:
            sway("workspace number " + m.group(1))
    elif "dsp.focus" in cmd and win:
        sway(con(win) + " focus")
    elif "dsp.focus" in cmd or cmd.startswith("workspace "):
        if m:
            sway("workspace number " + m.group(1))
    elif "dsp.window.close" in cmd and win:
        sway(con(win) + " move container to workspace \"%s\"" % CLOSED)
    elif "exec_cmd" in cmd:
        subprocess.Popen(["sh", "-c", re.sub(r"\\(.)", r"\1", re.search(r'exec_cmd\("(.*)"\)', cmd).group(1))])
    else:
        return "unknown in the render: " + cmd
    return "ok"


def answer(req):
    if req.startswith("[[BATCH]]"):
        return "\n\n\n".join(answer(r.strip()) for r in req[9:].split(";") if r.strip())
    name = re.sub(r"^\w*/", "", req)
    if name.startswith("dispatch "):
        return dispatch(name[9:].strip())
    if name.startswith(("eval", "keyword")):
        return "ok"
    if name == "status":
        return json.dumps({"configProvider": "lua"})
    if name == "clients":
        return json.dumps(windows()[0])
    if name == "activewindow":
        return json.dumps(windows()[1] or {})
    if name == "workspaces":
        return json.dumps(desktops())
    if name == "activeworkspace":
        return json.dumps(active())
    if name == "monitors":
        return json.dumps(monitors())
    return "{}"


def serve():
    os.makedirs(DIR, exist_ok=True)
    listeners = []

    def listen(name):
        path = os.path.join(DIR, name)
        if os.path.exists(path):
            os.remove(path)
        s = socket.socket(socket.AF_UNIX)
        s.bind(path)
        s.listen(16)
        return s

    requests, events = listen(".socket.sock"), listen(".socket2.sock")

    in_turn = threading.Lock()  # as Hyprland does it: a move is over before the focus after it

    def one(c):
        with in_turn, c:
            try:
                c.sendall(answer(c.recv(65536).decode()).encode())
            except OSError:
                pass

    def loop():
        while True:
            threading.Thread(target=one, args=(requests.accept()[0],), daemon=True).start()

    def takers():
        while True:
            listeners.append(events.accept()[0])

    def say(line):
        for c in listeners[:]:
            try:
                c.sendall((line + "\n").encode())
            except OSError:
                listeners.remove(c)

    threading.Thread(target=loop, daemon=True).start()
    threading.Thread(target=takers, daemon=True).start()
    sub = subprocess.Popen(["swaymsg", "-r", "-m", "-t", "subscribe", '["window","workspace"]'], stdout=subprocess.PIPE, text=True)
    for line in sub.stdout:
        ev = json.loads(line)
        if "container" in ev:
            c = ev["container"]
            addr = "%x" % c["id"]
            if ev["change"] == "focus":
                recent[:] = [c["id"]] + [i for i in recent if i != c["id"]]
            if ev["change"] == "new":
                say("openwindow>>%s,%s,%s,%s" % (addr, active()["name"], c.get("app_id") or "", c.get("name") or ""))
            elif ev["change"] == "close":
                say("closewindow>>" + addr)
            elif ev["change"] == "move":
                say("movewindow>>%s,%s" % (addr, active()["name"]))
            if ev["change"] in ("focus", "close"):
                say("activewindow>>%s,%s" % (c.get("app_id") or "", c.get("name") or ""))
                say("activewindowv2>>" + addr)
        elif ev["change"] == "focus":
            n = desktop(ev["current"])
            say("workspace>>%d" % n)
            say("workspacev2>>%d,%d" % (n, n))
        elif ev["change"] in ("init", "empty"):
            n = desktop(ev["current"])
            word = "createworkspace" if ev["change"] == "init" else "destroyworkspace"
            say("%s>>%d" % (word, n))
            say("%sv2>>%d,%d" % (word, n, n))


def pictures():
    os.makedirs(PICTURES, exist_ok=True)
    back = active()["id"]
    for d in desktops():
        if not d["windows"]:
            continue
        sway("workspace number %d" % d["id"])
        time.sleep(1)
        for w in windows()[0]:
            if w["workspace"]["id"] == d["id"]:
                box = "%d,%d %dx%d" % (*w["at"], *w["size"])
                subprocess.run(["grim", "-g", box, os.path.join(PICTURES, w["address"] + ".png")], check=True)
    sway("workspace number %d" % back)
    with open(os.path.join(PICTURES, "home.json"), "w") as f:
        json.dump([[w["address"], w["workspace"]["id"]] for w in windows()[0]], f)


def home():
    for address, ws in json.load(open(os.path.join(PICTURES, "home.json"))):
        sway("[con_id=%d] move container to workspace %d" % (int(address, 16), ws))


if os.path.basename(sys.argv[0]) == "hyprctl":
    args = [a for a in sys.argv[1:] if a not in ("-j", "--batch")]
    s = socket.socket(socket.AF_UNIX)
    s.connect(os.path.join(DIR, ".socket.sock"))
    s.sendall((("[[BATCH]]" if "--batch" in sys.argv else "j/" if "-j" in sys.argv else "") + " ".join(args)).encode())
    while data := s.recv(65536):
        sys.stdout.write(data.decode())
elif sys.argv[1:] == ["serve"]:
    serve()
elif sys.argv[1:] == ["pictures"]:
    pictures()
elif sys.argv[1:] == ["home"]:
    home()
else:
    sys.exit(__doc__)
