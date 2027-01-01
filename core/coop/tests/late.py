"""late.py coop_test.exe ROM SAVE: who is a little behind is not left out (two reports of 1 Jan 2027). Last line: "late: good" or "late: BAD".

boss: two run into the room of Bowser in World 1, two are still behind the wall that closes there. They hung in the air in their bubbles for the whole scene.
goal: a camera each, three are at the pole of 1-1, the fourth is 450 dots behind. He had to stand still where he was, and the level ended without him."""
import json, os, re, subprocess, sys, tempfile
from concurrent.futures import ThreadPoolExecutor

EXE, ROM, SAVE = map(os.path.abspath, sys.argv[1:4])
FOLDER = tempfile.mkdtemp()
BEGIN = "0 0 A\n46 54 RIGHT\n95 100 A\n180 186 A\n270 276 A\n"


def keys(name, lines):
    path = os.path.join(FOLDER, name + ".txt")
    with open(path, "w") as f: f.write(BEGIN + lines)
    return ["--p", path]


AHEAD = keys("ahead", "310 4000 RIGHT\n" + "".join("%d %d A\n" % (n, n + 22) for n in range(400, 4000, 45)))
BEHIND = keys("behind", "400 800 RIGHT\n")
RUNS = keys("runs", "620 1500 RIGHT\n620 1500 Y\n" + "".join("%d %d A\n" % (n, n + 26) for n in range(625, 1500, 40)))
CASES = {"boss, a camera each": (["--own-camera", "--level", "0", "7", "2", "--steps", "1200"] + AHEAD * 2 + BEHIND * 2),
         "boss, one picture": (["--level", "0", "7", "2", "--steps", "1200"] + AHEAD * 2 + BEHIND * 2),
         "goal, a camera each": (["--own-camera", "--level", "0", "0", "0", "--steps", "1300", "--put", "3950", "300", "30", "310", "--put-speed", "60", "--spots", "600", "612", "3950,300,3930,300,3920,300,3500,300"] + RUNS * 4),
         "goal, one picture": (["--level", "0", "0", "0", "--steps", "1300", "--put", "3950", "300", "30", "310", "--put-speed", "60", "--spots", "600", "612", "3950,300,3930,300,3920,300,3700,300"] + RUNS * 4)}


def one(name):
    base = [EXE, ROM, "--mode", "campaign", "--players", "4", "--start", "map", "--continue", "--save", SAVE, "--no-draw"] + CASES[name]
    text = subprocess.run(base + ["--log", "2"], capture_output=True, text=True, creationflags=0x08000000, timeout=300).stdout
    rows = []
    for l in text.split("\n"):
        m = re.match(r"step (\d+) (\{.*)", l)
        s = json.loads(m[2]) if m else {}
        if s.get("scene") == "level" and len(s.get("players", [])) == 4: rows.append((int(m[1]), s["time"], s["players"]))
    bad = []
    if name.startswith("boss"):
        begins = next((n for n, _, p in rows if n > 700 and p[0]["animation"] == 142), None)
        if begins is None: return name, ["no scene"]
        for n, _, p in rows:
            if n == begins // 2 * 2 + 100: bad += ["player %d is not there" % (i + 1) for i in range(4) if not p[i]["plays"] or p[i]["animation"] != 142]
    else:
        hangs = [next((n for n, _, p in rows if n > 612 and p[i]["animation"] in (41, 42)), None) for i in range(4)]
        bad += ["player %d never came to the pole" % (i + 1) for i in range(4) if hangs[i] is None]
    back = subprocess.run(base + ["--rollback", "8", "--rarely", "5"], capture_output=True, text=True, creationflags=0x08000000, timeout=400).stdout.strip().split("\n")[-1]
    if ", 0 bad rollbacks" not in back: bad.append(back)
    return name, bad


with ThreadPoolExecutor(4) as pool: result = list(pool.map(one, CASES))
for name, bad in result: print("%s: %s" % (name, "; ".join(bad) or "ok"))
print("late:", "BAD" if any(b for _, b in result) else "good")
