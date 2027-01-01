"""watching.py coop_test.exe ROM SAVE BUTTONS: a camera each, no life left, and his friends are far away: he watches one of them, and no picture stays black.

Up to 1.0.99 the picture of player 1 closed and opened for ever (report of 31 Dec 2026). Last line: "watching: good" or "watching: BAD"."""
import glob, itertools, os, subprocess, sys, tempfile
from concurrent.futures import ThreadPoolExecutor

EXE, ROM, SAVE, START = map(os.path.abspath, sys.argv[1:5])
FOLDER = tempfile.mkdtemp()
CASES = {"one": [(0, 700)], "two in turn": [(2, 700), (0, 760)], "both at once": [(2, 700), (0, 700)]}


def dark(path):
    data = open(path, "rb").read()
    body = data[int.from_bytes(data[10:14], "little"):]
    upside = int.from_bytes(data[22:26], "little", signed=True) < 0      # a BMP begins at the bottom, unless its height is below 0
    upper = body[:len(body) // 2] if upside else body[len(body) // 2:]
    some = [upper[i + k] for i in range(0, len(upper) - 4, 388) for k in range(3)]      # four bytes each, the last one is not a colour
    return sum(some) / max(1, len(some)) < 6


def one(job):
    (name, lost), view = job
    tag = os.path.join(FOLDER, "%s%d_" % (name.replace(" ", ""), view))
    line = [EXE, ROM, "--mode", "campaign", "--players", "3", "--own-camera", "--start", "map", "--continue", "--save", SAVE, "--level", "0", "0", "0", "--p", START, "--steps", "1500",
            "--view", str(view), "--shots", "50", tag, "--put", "1500", "300", "30", "2000", "--put-who", "2", "--lives", "680", "0"]
    for player, step in lost: line += ["--kill", str(player), str(step)]
    subprocess.run(line, capture_output=True, creationflags=0x08004000, timeout=200)
    row = [dark(f) for f in sorted(glob.glob(tag + "*.bmp"))][8:]
    return name, view, max((len(list(g)) for k, g in itertools.groupby(row) if k), default=0), len(row)


with ThreadPoolExecutor(4) as pool: bad = [r for r in pool.map(one, itertools.product(CASES.items(), range(3))) if r[2] > 2 or r[3] < 15]
for name, view, black, seen in bad: print("%s, picture of player %d: black for %d of %d" % (name, view + 1, black, seen))
print("watching:", "BAD" if bad else "good")
