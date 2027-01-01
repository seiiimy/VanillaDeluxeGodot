"""The prize for eight red coins with several players: who plays gets one of his own, over his own head. Up to 1.0.98 there was one, and it hung over the first player,
also when he was out of the level: then nobody got it.

    py -3.12 prizes.py coop_test.exe ROM SAVE KEYS      last line: "red coins: good" or "red coins: BAD"
"""
import json, os, re, subprocess, sys
from concurrent.futures import ThreadPoolExecutor

EXE, ROM, SAVE, KEYS = map(os.path.abspath, sys.argv[1:5])
RING = ["--level", "0", "0", "1", "--put-who", "2", "--put", "176", "380", "110", "150", "--put", "304", "370", "151", "180", "--red-coins", "460", "--steps", "900"]
OUT = ["--level", "0", "4", "0", "--put-who", "2", "--put", "4160", "690", "150", "420", "--put", "4240", "604", "421", "440", "--red-coins", "700", "--steps", "1100", "--lives", "420", "1", "--kill", "0", "450"]
RUNS = [("first one out", 2, OUT, [1]), ("three", 3, RING, [0, 1, 2]), ("four", 4, RING, [0, 1, 2, 3]), ("a camera each", 2, RING + ["--own-camera"], [0, 1])]


def run(r):
    what, players, more, want = r
    base = [EXE, ROM, "--mode", "campaign", "--players", str(players), "--start", "map", "--continue", "--save", SAVE, *["--p", KEYS] * players, "--no-draw", "--put-speed", "60", *more]
    text = subprocess.run(base + ["--find", "31", "--log", "1"], capture_output=True, text=True, creationflags=0x08000000, timeout=200).stdout
    bad = []
    got = sorted(int(m, 16) >> 16 & 3 for m in re.findall(r"kind 31 param ([0-9a-f]*108[789]) ", text))
    if got != want: bad.append("prizes for %s, not for %s" % (got, want))
    power = [json.loads(l.split(" ", 2)[2])["players"][1]["power"] for l in text.split("\n") if l.startswith("step ") and '"scene":"level"' in l and '"slot":1' in l]
    if not power or power[-1] != 1: bad.append("the one who took the last coin has nothing")
    back = subprocess.run(base + ["--rollback", "8"], capture_output=True, text=True, creationflags=0x08000000, timeout=300).stdout.strip().split("\n")[-1]
    if ", 0 bad rollbacks" not in back: bad.append(back)
    return what, bad


with ThreadPoolExecutor(3) as pool: results = list(pool.map(run, RUNS))
for what, bad in results: print(what, ":", "; ".join(bad) or "ok")
print("red coins:", "BAD" if any(b for _, b in results) else "good")
