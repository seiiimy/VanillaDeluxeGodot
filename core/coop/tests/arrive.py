"""Arriving together: out of the red pipe of 2-6 onto a platform that drives off, out of the door of 2-Tower, up the vine of 4-2. Nobody loses a life, all begin in
the same place, one comes after the other, and going back in time changes nothing.

    py -3.12 arrive.py coop_test.exe ROM SAVE KEYS      last line: "arriving: good" or "arriving: BAD"
"""
import json, os, re, subprocess, sys
from concurrent.futures import ThreadPoolExecutor

EXE, ROM, SAVE, KEYS = map(os.path.abspath, sys.argv[1:5])
RUNS = [("pipe", "1 5 1", 3, []), ("pipe", "1 5 1", 2, ["--own-camera"]), ("door", "1 7 1", 3, []), ("door", "1 7 1", 2, ["--own-camera"]), ("vine", "3 1 1", 4, []), ("vine", "3 1 1", 2, ["--own-camera"])]


def run(r):
    what, level, players, more = r
    base = [EXE, ROM, "--mode", "campaign", "--players", str(players), "--start", "map", "--continue", "--save", SAVE, "--level", *level.split(), "--p", KEYS, "--no-draw", *more]
    text = subprocess.run(base + ["--steps", "1000", "--log", "2"], capture_output=True, text=True, creationflags=0x08000000, timeout=200).stdout
    rows = []
    for l in text.split("\n"):
        m = re.match(r"step (\d+) (\{.*)", l)
        if m:
            s = json.loads(m[2])
            if s.get("scene") == "level" and len(s.get("players", [])) >= players: rows.append((int(m[1]), s["lives"], [(p["x"] >> 12, -p["y"] >> 12) for p in s["players"][:players]]))
    bad = []
    if not rows: return r, ["no level"]
    if rows[-1][1] < rows[0][1]: bad.append("lives %d -> %d" % (rows[0][1], rows[-1][1]))
    if what != "pipe" and len({x for x, _ in rows[0][2]}) != 1: bad.append("not one place: %s" % (rows[0][2],))
    axis = 1 if what == "vine" else 0
    if what != "door":                                    # who comes later is moved later
        first = [next((n for n, _, p in rows if p[i][axis] != rows[4][2][i][axis]), 9999) for i in range(players)]
        if any(b - a < 10 for a, b in zip(first, first[1:])): bad.append("not one after the other: %s" % first)
    back = subprocess.run(base + ["--steps", "900", "--rollback", "8"], capture_output=True, text=True, creationflags=0x08000000, timeout=300).stdout.strip().split("\n")[-1]
    if ", 0 bad rollbacks" not in back: bad.append(back)
    return r, bad


with ThreadPoolExecutor(3) as pool: results = list(pool.map(run, RUNS))
for r, bad in results: print(r[0], "players", r[2], *r[3], ":", "; ".join(bad) or "ok")
print("arriving:", "BAD" if any(b for _, b in results) else "good")
