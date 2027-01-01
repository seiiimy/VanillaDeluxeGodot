"""A boss appears, and everybody waits for him: up to 1.0.98 only the nearest player was stopped, the others ran on (to the switch of Bowser's bridge, for one).

    py -3.12 bosses_wait.py coop_test.exe ROM SAVE      last line: "bosses: good" or "bosses: BAD"

Everybody runs to the right and hops. While one is held by the scene, the others may only finish their jump.
"""
import json, os, re, subprocess, sys, tempfile
from concurrent.futures import ThreadPoolExecutor

EXE, ROM, SAVE = map(os.path.abspath, sys.argv[1:4])
ROOMS = {'E10': (4, 9, 1), 'C09': (2, 8, 1), 'F11': (5, 10, 1), 'G11': (6, 10, 1), 'H11': (7, 10, 1), 'H12': (7, 11, 2), 'B09': (1, 8, 2), 'D10': (3, 9, 1), 'A08': (0, 7, 2), 'A07': (0, 6, 1), 'B08': (1, 7, 2), 'C08': (2, 7, 1), 'D09': (3, 8, 1), 'E09': (4, 8, 1), 'F09': (5, 8, 1), 'F10': (5, 9, 1), 'G10': (6, 9, 1), 'H09': (7, 8, 1), 'H10': (7, 9, 1)}
LANDED = 130      # steps after which everybody stands: who was behind the wall comes in his bubble and is set down (1.0.992), before that he hung there until the end
KEYS = os.path.join(tempfile.mkdtemp(), "hop.txt")
with open(KEYS, "w") as f:
    f.write("0 0 A\n46 54 RIGHT\n95 100 A\n180 186 A\n270 276 A\n310 4000 RIGHT\n" + "".join("%d %d A\n" % (n, n + 22) for n in range(400, 4000, 45)))


def run(r):
    name, players, more = r
    base = [EXE, ROM, "--mode", "campaign", "--players", str(players), "--start", "map", "--continue", "--save", SAVE, "--level", *map(str, ROOMS[name]), *["--p", KEYS] * players, "--no-draw", *more]
    text = subprocess.run(base + ["--steps", "2000", "--log", "1"], capture_output=True, text=True, creationflags=0x08000000, timeout=300).stdout
    rows, won = [], set()      # won: the steps in which somebody stands in the pose of the one who has won
    for l in text.split("\n"):
        m = re.match(r"step (\d+) (\{.*)", l)
        if m and '"scene":"level"' in m[2]: rows.append((int(m[1]), [(p["x"] >> 12, -p["y"] >> 12, p["plays"]) for p in json.loads(m[2])["players"][:players]]))
        if m and '"animation":135' in m[2].replace(" ", ""): won.add(int(m[1]))
    scenes, bad, i = [], [], 100
    while i + 100 < len(rows):                          # one who runs and hops all the time stands for 90 steps: the scene holds him
        held = [k for k in range(players) if rows[i][1][k][2] and all(rows[j][1][k] == rows[i][1][k] for j in range(i, i + 90))]
        if not held: i += 1; continue
        k, end = held[0], i
        while end + 1 < len(rows) and rows[end + 1][1][k] == rows[i][1][k]: end += 1
        scenes.append("%d to %d" % (rows[i][0], rows[end][0]))
        for o in range(players):
            if end - i > 150 and rows[i + LANDED][1][o][2] and rows[end - 1][1][o][2] and any(rows[j][1][o] != rows[i + LANDED][1][o] for j in range(i + LANDED, end - 9)): bad.append("player %d moves while player %d waits (%s)" % (o + 1, k + 1, scenes[-1]))
            if o == k and end == len(rows) - 1 and rows[end][0] not in won and scenes[:-1] and rows[i][0] - int(scenes[-2].split(" to ")[1]) < 60: bad.append("player %d never goes on" % (k + 1))
        i = end + 1
    back = subprocess.run(base + ["--steps", "1500", "--rollback", "8"], capture_output=True, text=True, creationflags=0x08000000, timeout=400).stdout.strip().split("\n")[-1]
    if ", 0 bad rollbacks" not in back: bad.append(back)
    return r, scenes, bad


jobs = [(n, p, m) for n in ROOMS for p, m in ((2, ["--own-camera"]), (3, []))]
with ThreadPoolExecutor(6) as pool: results = list(pool.map(run, jobs))
for (n, p, m), scenes, bad in results: print(n, "players", p, *m, ": scene", ", ".join(scenes) or "none", "|", "; ".join(bad) or "ok")
print("bosses:", "BAD" if any(b for _, _, b in results) or not any(s for _, s, _ in results) else "good")
