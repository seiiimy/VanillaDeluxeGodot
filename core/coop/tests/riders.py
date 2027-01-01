"""riders.py coop_test.exe ROM SAVE BUTTONS: the balance platforms of 1-5 forget whoever has left them, whichever player it was.

Each player in turn falls onto one side, is taken away again, and the platform has to come to a stop. Up to 1.0.99 only players 1 and 2 were forgotten: after
player 3 or 4 had touched it once it went on to its end and stood still there for good (report of 31 Dec 2026). Last line: "riders: good" or "riders: BAD"."""
import os, re, subprocess, sys
from concurrent.futures import ThreadPoolExecutor

EXE, ROM, SAVE, START = map(os.path.abspath, sys.argv[1:5])
PLATFORM, LEFT = 176, 2544
base = [EXE, ROM, "--mode", "campaign", "--players", "4", "--start", "map", "--continue", "--save", SAVE, "--level", "0", "4", "0", "--p", START, "--no-draw", "--own-camera"]


def height(who, step, *more):
    text = subprocess.run(base + ["--put-who", str(who), "--steps", str(step + 1), "--objects", str(step), *more], capture_output=True, text=True, creationflags=0x08000000, timeout=200).stdout
    for m in re.finditer(r"^\d+ kind (\d+) .* pos (-?\d+) (-?\d+) vel", text, re.M):
        if int(m[1]) == PLATFORM and abs((int(m[2]) >> 12) - LEFT) < 24: return -int(m[3]) / 4096
    return None


def one(who):
    start = height(who, 760, "--put", str(LEFT), "560", "30", "2000")       # he waits above it: it stands
    there = ["--put", str(LEFT), str(int(start) - 40), "30", "520", "--put", str(LEFT - 200), "500", "565", "2000"]      # falls onto it, and flies away after 45 steps
    return who, start, [height(who, at, *there) for at in (790, 850, 960, 1100)]


bad = 0
with ThreadPoolExecutor(4) as pool:
    for who, start, seen in pool.map(one, (1, 2, 3, 4)):
        moved = None not in seen and max(seen) > start + 1
        stands = moved and abs(seen[3] - seen[2]) < 1
        bad += not stands
        print("player %d: at %s, then %s: %s" % (who, start, seen, "stops when he has left" if stands else "it never moved" if not moved else "GOES ON WITHOUT HIM"))
print("riders:", "BAD" if bad else "good")
