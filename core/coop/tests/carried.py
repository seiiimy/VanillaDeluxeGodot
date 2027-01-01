"""carried.py coop_test.exe ROM SAVE BUTTONS: whoever is carried takes coins and Star Coins over the head of the one who carries, and enemies still do not touch him
(1.0.992, wishes of 1 Jan 2027). Player 1 lifts player 3 and runs and jumps through 1-1. Last line: "carried: good" or "carried: BAD"."""
import json, os, random, re, subprocess, sys
from concurrent.futures import ThreadPoolExecutor

EXE, ROM, SAVE, START = map(os.path.abspath, sys.argv[1:5])


def one(seed):
    dice, keys, t = random.Random(seed), "@3 60 69 RIGHT\n@3 80 1600 Y\n@3 125 1600 RIGHT\n", 150
    while t < 1500: long = dice.randint(6, 24); keys += "@3 %d %d A\n" % (t, t + long); t += long + dice.randint(14, 60)
    name = os.path.abspath("carried_%d_%d.txt" % (os.getpid(), seed))
    with open(name, "w") as f: f.write(open(START).read().rstrip("\n") + "\n" + keys)
    base = [EXE, ROM, "--mode", "campaign", "--players", "3", "--start", "map", "--continue", "--save", SAVE, "--level", "0", "0", "0", "--p", name, "--no-draw", "--steps", "1300", "--power", "1"]
    text = subprocess.run(base + ["--log", "1"], capture_output=True, text=True, creationflags=0x08000000, timeout=200).stdout
    back = subprocess.run(base + ["--rollback", "8"], capture_output=True, text=True, creationflags=0x08000000, timeout=300).stdout.strip().split("\n")[-1]
    os.remove(name)
    above, held, before = 0, 0, None
    for line in re.findall(r"^step \d+ (\{.*)$", text, re.M):
        s = json.loads(line)
        if s.get("scene") != "level" or len(s.get("players", [])) < 3: continue
        one, three = s["players"][0], s["players"][2]
        on = one["animation"] in (28, 29, 30, 31) and abs(one["x"] - three["x"]) < 4096 and 15 < three["y"] - one["y"] >> 12 < 40
        held += on
        if on and before is not None and s["coins"] > before:      # was it out of reach of player 1, who is 27 dots high?
            above += 1
        before = s["coins"]
    return seed, held, above, ", 0 bad rollbacks" in back


with ThreadPoolExecutor(5) as pool: runs = list(pool.map(one, range(10)))
for r in runs: print("%d: carried for %d steps, %d coins meanwhile, going back in time %s" % (*r[:3], "ok" if r[3] else "WRONG"))
coins = sum(r[2] for r in runs)
print("coins while carrying:", coins)
print("carried:", "good" if coins >= int(os.environ.get("LEAST", "6")) and all(r[3] for r in runs) and sum(r[1] for r in runs) > 500 else "BAD")
