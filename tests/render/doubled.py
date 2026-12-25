#!/usr/bin/env python3
"""Is the app seen twice? A film of a slow swipe from the bottom edge (touches/slow_start):
the app's window shrinks under the finger. What it leaves free has to look like the gap
around it, the wallpaper; where the window that stays in place shines through behind its own
card, the pixels are neither the window nor the gap.

  doubled.py FILM     exit 1 and the number of such frames

FILM starts with the app on the screen, in colours far from the wallpaper's."""
import subprocess, sys
import numpy as np


def frames(path, w, h):
    raw = subprocess.run(["ffmpeg", "-nostdin", "-v", "error", "-i", path, "-vf", "scale=%d:%d" % (w, h), "-fps_mode", "passthrough", "-f", "rawvideo", "-pix_fmt", "rgb24", "-"],
                         capture_output=True, check=True).stdout
    return np.frombuffer(raw, np.uint8).reshape(-1, h, w, 3)[..., 1].astype(float)  # green will do


film = frames(sys.argv[1], 480, 1056)
# rows down the left side: a column in the gap, and one just inside the window
inside, gap = film[:, 200:1000, 9], film[:, 200:1000, 2]
clear = np.abs(inside[0] - gap[0]) > 60
if clear.sum() < 100:
    sys.exit("the app and the wallpaper look alike here: use a window of another colour")
neither = (np.abs(inside - inside[0]) > 14) & (np.abs(inside - gap) > 5)
seen = int((neither[:, clear].mean(axis=1) > 0.5).sum())
print("%s: %d of %d frames show the app twice" % (sys.argv[1], seen, len(film)))
sys.exit(1 if seen > 2 else 0)  # the card's own soft edge passes in a frame or two
