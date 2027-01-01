"""comes_in.py coop_test.exe ROM SAVE BUTTONS: no enemy is made inside of what a wide screen shows, also when the shared picture has gone back for several players
(up to 1.0.991 Goombas appeared 10 dots inside of it: report of 1 Jan 2027). Last line: "enemies: good" or "enemies: BAD"."""
import os, re, subprocess, sys
from concurrent.futures import ThreadPoolExecutor

EXE, ROM, SAVE, START = map(os.path.abspath, sys.argv[1:5])
KINDS = "83,84,85,86,87,88,89,90,91,92,93,95,96,23,33,40,52,53,54,56,57"
JOBS = [(level, players) for level in ("0 0 0", "0 1 0", "4 0 0") for players in (2, 3, 4)]


def one(job):
    level, players = job
    text = subprocess.run([EXE, ROM, "--mode", "campaign", "--players", str(players), "--start", "map", "--continue", "--save", SAVE, "--level", *level.split(), "--p", START, "--no-draw", "--steps",
                           "3200", "--power", "1", "--bot", str(2 ** players - 1), "--find", KINDS, "--numbers", "-7"], capture_output=True, text=True, creationflags=0x08000000, timeout=280).stdout
    views = {int(s): [int(v) / 4096 for v in r] for s, *r in re.findall(r"^step (\d+) player 1:.* left (-?\d+) top (-?\d+) wide (-?\d+) high (-?\d+)", text, re.M)}
    made, seen, widest = 0, [], 0
    for s, kind, x, y in ((int(v) for v in m) for m in re.findall(r"^step (\d+): kind (\d+) param \w+ at (-?\d+) (-?\d+)", text, re.M)):
        if s not in views or s < min(views) + 5: continue
        left, top, wide, high = views[s]
        made += 1; widest = max(widest, wide)
        if min(x - (left - wide / 6), left + wide * 7 / 6 - x) > 4 and top - 8 < -y < top + high + 24: seen.append((s, kind, x))
    return job, made, widest, seen


bad = 0
with ThreadPoolExecutor(4) as pool:
    for job, made, widest, seen in pool.map(one, JOBS):
        bad += bool(seen) or made == 0
        print(job, "%d enemies, picture up to %d wide, in the picture: %s" % (made, widest, seen or "none"))
print("enemies:", "BAD" if bad else "good")
