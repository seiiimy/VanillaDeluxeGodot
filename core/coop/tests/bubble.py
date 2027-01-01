"""The bubble and the houses of the Toads with several players (wishes of 1 Jan 2027).

L and R together put a player into his bubble. He stays there until he presses jump or a friend touches him, also after he has lost a life. In a house of the Toads
everybody waits while the Toad shows what there is, and everybody gets the prize.

    py -3.12 bubble.py coop_test.exe ROM SAVE KEYS      last line: "bubble: good" or "bubble: BAD"
"""
import json, os, re, subprocess, sys
from concurrent.futures import ThreadPoolExecutor

EXE, ROM, SAVE, KEYS = map(os.path.abspath, sys.argv[1:5])


def run(players, level, more, *keys):
    files = []
    for i in range(players):
        name = os.path.abspath("bubble_%d_%d_%d.txt" % (os.getpid(), id(keys), i)); files.append(name)
        with open(name, "w") as f: f.write((open(KEYS).read().rstrip("\n") + "\n" if i == 0 else "") + "".join("@3 %s\n" % k for k in (keys[i] if i < len(keys) else [])))
    base = [EXE, ROM, "--mode", "campaign", "--players", str(players), "--start", "map", "--continue", "--save", SAVE, "--level", *level.split(), "--no-draw", *more]
    for n in files: base += ["--p", n]
    text = subprocess.run(base + ["--log", "1"], capture_output=True, text=True, creationflags=0x08000000, timeout=200).stdout
    back = subprocess.run(base + ["--rollback", "8"], capture_output=True, text=True, creationflags=0x08000000, timeout=300).stdout.strip().split("\n")[-1]
    for n in files: os.remove(n)
    rows = []
    for l in text.split("\n"):
        m = re.match(r"step (\d+) (\{.*)", l)
        if m:
            s = json.loads(m[2])
            if s.get("scene") == "level" and len(s.get("players", [])) >= players: rows.append(s["players"])
    return rows, [] if ", 0 bad rollbacks" in back else [back]


def inside(rows, who): return [k for k, r in enumerate(rows) if r[who]["returns"]]


def own():                                   # L and R, 500 steps of nothing, then jump
    rows, bad = run(2, "0 0 0", ["--steps", "1150"], [], ["100 103 L+R", "700 703 B"])
    at = inside(rows, 1)
    if not at or at[0] > 110: return bad + ["L and R do nothing"]
    if at[-1] < 690: bad.append("out of it by himself after %d steps" % (at[-1] - at[0]))
    if at[-1] > 740: bad.append("jump does not let him out")
    return bad


def friend():                                # player 1 jumps into it
    rows, bad = run(2, "0 0 0", ["--steps", "1150"], ["500 530 B"], ["100 103 L+R"])
    at = inside(rows, 1)
    return bad + ([] if at and 490 < at[-1] < 560 else ["touched at 500 to 530, in the bubble %s" % (at[:1] + at[-1:])])


def lost():                                  # a lost life ends in the bubble, too
    rows, bad = run(2, "0 0 0", ["--steps", "1400", "--kill", "1", "450"])
    at = inside(rows, 1)
    return bad + ([] if at and at[-1] == len(rows) - 1 else ["he lost a life and came back by himself: %s of %d" % (at[:1] + at[-1:], len(rows))])


def pit():                                   # whoever falls into a pit is seen once more, and comes back in the bubble
    rows, bad = run(2, "0 0 0", ["--steps", "1100", "--put-who", "2", "--put", "3560", "440", "30", "330", "--put", "3600", "440", "331", "400", "--put-speed", "60"], ["%d %d B" % (k, k + 6) for k in range(40, 1040, 40)])
    hop = [r[1]["y"] >> 12 for r in rows if r[1]["animation"] == 94 and not r[1]["plays"]]
    return bad + ([] if hop and max(hop) > -475 and inside(rows, 1)[-1:] == [len(rows) - 1] else ["hop %s, bubble %s" % (hop and max(hop), inside(rows, 1)[-1:])])


def house(level):
    rows, bad = run(3, level, ["--steps", "1400"], ["30 1200 RIGHT"], ["30 1200 RIGHT"], ["30 1200 LEFT"])
    x = [[p["x"] >> 12 for p in r] for r in rows]
    moved = [i for i in range(3) if max(r[i] for r in x[110:280]) - min(r[i] for r in x[110:280]) > 2]
    if moved: bad.append("walks while the Toad shows it: player %s" % [i + 1 for i in moved])
    if all(x[-1][i] == x[110][i] for i in range(2)): bad.append("nobody can move afterwards")
    return bad


def prize():
    rows, bad = run(3, "8 1 0", ["--steps", "2300", "--put-who", "2", "--put", os.environ.get("BX", "384"), os.environ.get("BY", "470"), "300", "420"], [], ["%d %d B" % (k, k + 14) for k in range(430, 1500, 50)])
    last = [p["reserve"] for p in rows[-1]] if rows else []
    first = [p["reserve"] for p in rows[40]] if rows else []
    worn = [p["power"] for p in rows[-1]] if rows else []
    if not last or any(a == b for a, b in zip(first, last)): bad.append("prize: %s -> %s, worn %s" % (first, last, worn))
    return bad


JOBS = [("own button", own, ()), ("a friend", friend, ()), ("a lost life", lost, ()), ("a pit", pit, ()), ("all look on, 1", house, ("8 0 0",)), ("all look on, 2", house, ("8 1 0",)), ("prize for all", prize, ())]
with ThreadPoolExecutor(3) as pool: results = list(pool.map(lambda j: (j[0], j[1](*j[2])), JOBS))
for what, bad in results: print(what, ":", "; ".join(bad) or "ok")
print("bubble:", "BAD" if any(b for _, b in results) else "good")
