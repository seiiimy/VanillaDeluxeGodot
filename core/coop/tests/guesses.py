"""guesses.py coop_test.exe ROM SAVE BUTTONS: online a PC plays ahead with buttons it only guesses and takes that back. Here it guesses wrong all the time, with everything a
3D look asks for after each step, and the game has to be the same as one that never guessed. No list of corners may point at nothing. Last line: "guesses: good" or "guesses: BAD"."""
import os, re, subprocess, sys, tempfile
from concurrent.futures import ThreadPoolExecutor

EXE, ROM, SAVE, START = map(os.path.abspath, sys.argv[1:5])
FOLDER = tempfile.mkdtemp()
JOBS = [(1, "2 1 0", []), (2, "4 8 0", ["--own-camera"]), (3, "4 8 0", []), (4, "0 7 2", ["--own-camera"])]


def one(job):
    seed, level, more = job
    base = [EXE, ROM, "--mode", "campaign", "--players", "4", "--start", "map", "--continue", "--save", SAVE, "--level", *level.split(), "--p", START, "--no-draw", "--steps", "1500", "--power", "2",
            "--grab", str(seed), *more]
    logs, text = [], ""
    for k, extra in enumerate(([], ["--lists", "--wrong", "11", "--rarely", str(2 + seed % 3)])):
        path = os.path.join(FOLDER, "%d_%d" % (seed, k))
        text = subprocess.run(base + extra + ["--hash-log", path], capture_output=True, text=True, creationflags=0x08004000, timeout=400).stdout
        with open(path, "rb") as f: logs.append(f.read().split(b"\n"))
    first = next((i for i, (a, b) in enumerate(zip(*logs)) if a != b), None)
    bad = [] if first is None else ["another game from step %d on" % first]
    if len(logs[0]) != len(logs[1]) or len(logs[0]) < 1400: bad.append("stopped: %d and %d steps" % (len(logs[0]), len(logs[1])))
    if "lists: 0 refused" not in text: bad.append((re.findall(r"lists: .*", text) or ["no lists"])[0])
    return level, bad


with ThreadPoolExecutor(4) as pool: result = list(pool.map(one, JOBS))
for level, bad in result: print("level %s: %s" % (level, "; ".join(bad) or "ok"))
print("guesses:", "BAD" if any(b for _, b in result) else "good")
