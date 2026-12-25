#!/usr/bin/env python3
"""What a log of moving things (services/MotionLog.qml) says about a gesture.

  analyse.py PATH...     PATH.log -> a report on stdout and in PATH.txt, a chart in PATH.svg,
                         and, if there is PATH.mp4 (and ffprobe), how evenly it was drawn

Per lift of the finger, for every thing that moves (px and px/s, logical):
  start     how late it moved after the finger was first heard, and how far it jumped then
  lift      its speed in the 48 ms before and the 32 ms after: weight keeps it
  jolt      the largest change of speed from one 1/60 s to the next, from the lift on
  moves     how long it went on after the lift
and then: standstills with the picture still over the screen, frames that came late.
"""
import json, subprocess, sys
from collections import defaultdict

STEP = 16  # ms: positions are read off at this pace, a frame at 60 Hz
SMALL = 1.0  # px: less is no movement


def at(points, t):
    """Where it was at t, between the two positions around it."""
    if t <= points[0][0]:
        return points[0][1]
    for (t0, v0), (t1, v1) in zip(points, points[1:]):
        if t0 <= t <= t1:
            return v0 + (v1 - v0) * (t - t0) / max(1, t1 - t0)
    return points[-1][1]


def speeds(points, start, end):
    """px/s over every STEP from start to end."""
    n = int((end - start) // STEP)
    v = [at(points, start + i * STEP) for i in range(n + 1)]
    return [(b - a) * 1000 / STEP for a, b in zip(v, v[1:])]


def merge(points):
    """One value per moment: the last."""
    return sorted({t: v for t, v in points}.items())


def analyse(path):
    tracks, fingers, lifts = defaultdict(list), [], []
    for line in open(path + ".log"):
        if not line.strip():
            continue
        t, name, value = line.split()
        t, value = int(t), float(value)
        if name.startswith("finger."):
            fingers.append(t)
        elif name == "release":
            lifts.append(t)
        else:
            tracks[name].append((t, value))
    if not tracks:
        return "%s: nothing moved" % path, {}
    zero = min([t for ps in tracks.values() for t, _ in ps] + fingers)
    up = tracks.pop("up", [])
    veil = tracks.pop("veil", [])
    tracks = {n: merge(ps) for n, ps in tracks.items()}
    out, facts = [path.rsplit("/", 1)[-1]], {}
    last = 0
    for i, lift in enumerate(lifts):
        until = min([f for f in fingers if f > lift + 5] + lifts[i + 1:i + 2] + [10**15])
        heard = min([f for f in fingers if last < f <= lift], default=None)
        if not any(last < t < until for ps in tracks.values() for t, _ in ps):
            continue
        out.append("  lift %d at %d ms" % (i + 1, lift - zero))
        for name, ps in sorted(tracks.items()):
            during = [p for p in ps if last < p[0] <= lift + 1]
            after = [p for p in ps if lift + 1 < p[0] < until]
            if not after or max(v for _, v in after) - min(v for _, v in after) < SMALL:
                continue
            start = ""
            if heard and len(during) > 2:
                # the first value only says where the thing was put when it appeared
                moved = next((k for k in range(2, len(during)) if abs(during[k][1] - during[k - 1][1]) >= SMALL), None)
                if moved:
                    start = "start %3d ms late, first step %3.0f px;  " % (during[moved][0] - heard, abs(during[moved][1] - during[moved - 1][1]))
            place = (during[-1:] or [(lift, after[0][1])])[0][1]
            path_ = during + [(lift + 1, place)] + after
            before_v = sum(speeds(path_, lift - 3 * STEP, lift + 1)) / 3
            then = speeds(path_, lift + 1, after[-1][0] + STEP)
            after_v = sum(then[:2]) / max(1, len(then[:2]))
            jolt = max([abs(b - a) for a, b in zip([before_v] + then, then)], default=0)
            facts["%d.%s" % (i + 1, name)] = {"before": before_v, "after": after_v, "jolt": jolt, "ms": after[-1][0] - lift}
            out.append("    %-13s %slift %+5.0f -> %+5.0f px/s;  jolt %5.0f;  moves %d ms" % (name, start, before_v, after_v, jolt, after[-1][0] - lift))
        gone = next((t for t, v in up if v == 0 and lift < t < until + 10**6), None)
        if gone and gone < until and heard:
            every = sorted(t for ps in tracks.values() for t, _ in ps if lift <= t <= gone)
            fade = next((t for t, v in veil if t > lift and v < 1), gone)
            still = fade - every[-1] if every else 0
            facts["%d.over" % (i + 1)] = {"gone": gone - lift, "still": still}
            out.append("    the picture is gone after %d ms, of which it stood still for %d ms" % (gone - lift, max(0, still)))
        last = lift
    moments = sorted({t for ps in tracks.values() for t, _ in ps})
    gaps = [b - a for a, b in zip(moments, moments[1:]) if 2 <= b - a <= 200]
    if gaps:
        mid = sorted(gaps)[len(gaps) // 2]
        late = [g for g in gaps if g > 2.5 * mid]
        out.append("  positions every %d ms; %d later than 2.5 times that, the longest %d ms" % (mid, len(late), max(gaps)))
    try:
        pts = [1000 * t for t in times(path + ".mp4")]
        d = sorted(b - a for a, b in zip(pts, pts[1:]))
        if d:
            out.append("  film: %d frames, half of them within %.0f ms of the one before" % (len(pts), d[len(d) // 2]))
    except (OSError, subprocess.CalledProcessError, KeyError):
        pass
    chart(path, {n: ps for n, ps in tracks.items() if max(v for _, v in ps) - min(v for _, v in ps) >= 5}, lifts, zero)
    return "\n".join(out), facts


def begins(film):
    """Seconds into a film where things begin to move: frames come one after another."""
    t = times(film)
    for a, b in zip(t, t[6:]):
        if b - a < 0.4:
            return max(0, a - 0.2)
    return 0


def times(film):
    out = subprocess.run(["ffprobe", "-v", "error", "-select_streams", "v", "-show_entries", "packet=pts_time", "-of", "json", film],
                         capture_output=True, text=True, check=True).stdout
    return sorted(float(f["pts_time"]) for f in json.loads(out)["packets"])


def chart(path, tracks, lifts, zero):
    """Position over time, one strip per thing, a line at every lift."""
    end = max([ps[-1][0] for ps in tracks.values()] + [zero + 1]) - zero
    w, h, svg = 900, 130, []
    x = lambda t: 110 + (t - zero) / end * (w - 130)
    for i, (name, ps) in enumerate(sorted(tracks.items())):
        lo, hi = min(v for _, v in ps), max(v for _, v in ps)
        y = lambda v: 20 + i * h + (v - lo) / (hi - lo) * (h - 30)
        svg.append('<text x="8" y="%d">%s</text>' % (30 + i * h, name))
        svg += ['<text x="8" y="%d" fill="#888">%d..%d px</text>' % (46 + i * h, lo, hi)]
        svg.append('<polyline fill="none" stroke="#3b82f6" stroke-width="1.5" points="%s"/>' % " ".join("%.1f,%.1f" % (x(t), y(v)) for t, v in ps))
        svg += ['<circle cx="%.1f" cy="%.1f" r="1.8" fill="#3b82f6"/>' % (x(t), y(v)) for t, v in ps]
    total = max(1, len(tracks)) * h + 20
    svg += ['<line x1="%.1f" x2="%.1f" y1="10" y2="%d" stroke="#ef4444" stroke-dasharray="4 3"/>' % (x(t), x(t), total - 20) for t in lifts]
    svg += ['<text x="%.1f" y="%d" fill="#888">%d ms</text>' % (x(zero + t) - 10, total - 4, t) for t in range(0, end, 200)]
    with open(path + ".svg", "w") as f:
        f.write('<svg xmlns="http://www.w3.org/2000/svg" width="%d" height="%d" font-family="sans-serif" font-size="12"><rect width="100%%" height="100%%" fill="white"/>%s</svg>' % (w, total, "".join(svg)))


if __name__ == "__main__":
    if len(sys.argv) < 2:
        sys.exit(__doc__)
    if sys.argv[1] == "--begins":  # for motion.sh, to cut the wait off a film
        print(begins(sys.argv[2]))
        sys.exit()
    for p in sys.argv[1:]:
        text, _ = analyse(p)
        print(text)
        with open(p + ".txt", "w") as f:
            f.write(text + "\n")
