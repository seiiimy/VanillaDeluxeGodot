"""every_course.py coop_test.exe rom.nds game.sav BUTTONS [GAMES [FIRST]]: do both PCs play the same game, in EVERY course and room?

Each game is played twice, once from the view of each player, with the same random buttons. Every number of the comparison has to be the same; the last one
is what online play compares: when that differs, a real online game stops. Four ways to play take turns: picking each other up and throwing, only running
around, the Mega Mushroom out of the box, and the suits of Deluxe mode. BUTTONS: a file for coop_test --p that starts the level and opens the box.

The first run of this test (30 Dec 2026) found five causes that random games in a few levels had never shown: the size of the other player's picture
(1-3), what belongs to a room but was set up for the shown player only (World 7), the volcano (World 8), haze, and the 1-Ups after a Mega Mushroom.
The sixth took a second look: the music came back at another time on the PC that shows Luigi, and Koopas dance to it. So the beat is compared, too.

Settings by the environment: PLAYERS (2 to 4), SHARED=1 (one picture for all), WORKERS, STEPS, HOW (0 to 3: only this way), ONLY ("0,2 6,7": only these
courses), ROOMS=1 (the first room of each course only)."""
import os
import random
import subprocess
import sys
import tempfile
import time
from concurrent.futures import ThreadPoolExecutor

EXE, ROM, SAVE, START = map(os.path.abspath, sys.argv[1:5])
GAMES = int(sys.argv[5]) if len(sys.argv) > 5 else 1
FIRST = int(sys.argv[6]) if len(sys.argv) > 6 else 0
PLAYERS = int(os.environ.get("PLAYERS", "2"))
SHARED = "SHARED" in os.environ
STEPS = os.environ.get("STEPS", "1900")
QUIET = getattr(subprocess, "CREATE_NO_WINDOW", 0) | getattr(subprocess, "BELOW_NORMAL_PRIORITY_CLASS", 0)
FILES = open(ROM, "rb").read()
ROOMS = [(w, c, r) for r in range(int(os.environ.get("ROOMS", "3"))) for w in range(8) for c in range(20) if b"%c%02d_%d.bin" % (65 + w, c + 1, r + 1) in FILES]
if os.environ.get("ONLY"):
    wanted = [tuple(map(int, x.split(","))) for x in os.environ["ONLY"].split()]
    ROOMS = [r for r in ROOMS if r[:2] in wanted]


def play(job):
    world, course, room, game = job
    dice = random.Random(game * 100000 + world * 1000 + course * 10 + room)
    how = int(os.environ.get("HOW", game % 4))
    line = [EXE, ROM, "--mode", "campaign", "--players", str(PLAYERS), "--start", "map", "--continue", "--save", SAVE, "--level", str(world), str(course), str(room),
            "--steps", STEPS, "--no-draw", "--beat", "--p", START, "--mash", str(dice.randint(1, 10 ** 6))]
    line += [] if SHARED else ["--own-camera"]
    line += ["--grab", str(dice.randint(1, 10 ** 6))] if how in (0, 3) else []
    line += ["--kept", "5"] if how == 2 else []
    line += ["--deluxe", str(dice.randint(0, 3))] if how == 3 else []
    line += ["--power", "2"] if dice.random() < 0.5 else []
    seen = []
    for view in (0, PLAYERS - 1):
        log = os.path.join(FOLDER, "%d_%d_%d_%d_%d.txt" % (*job, view))
        try:
            subprocess.run(line + ["--view", str(view), "--hash-log", log], capture_output=True, creationflags=QUIET, timeout=300)
        except subprocess.TimeoutExpired:
            return job, "too slow"
        if not os.path.exists(log):
            return job, "did not run"
        with open(log) as f:
            seen.append(f.read().split("\n"))
        os.remove(log)
        if os.path.exists(log + ".cam"):
            os.remove(log + ".cam")
    if not any(x.split()[1:2] == ["3"] for x in seen[0] if x):
        return job, "no level"
    first = ""
    for a, b in zip(*seen):
        if a == b:
            continue
        x, y = a.split(), b.split()
        parts = [i - 2 for i in range(2, len(x)) if x[i] != y[i]]
        if not first:
            first = "first difference in step %s, parts %s" % (x[0], parts)
        if len(x) - 3 in parts:
            return job, first + ", ONLINE PLAY STOPS in step " + x[0]
    return (job, first) if first else None


with tempfile.TemporaryDirectory() as FOLDER, ThreadPoolExecutor(int(os.environ.get("WORKERS", "5"))) as pool:
    began, games, wrong, stops, not_played = time.time(), 0, 0, 0, 0
    for result in pool.map(play, [(*r, g) for g in range(FIRST, FIRST + GAMES) for r in ROOMS]):
        games += 1
        if result is None:
            continue
        (world, course, room, game), text = result
        # as in the names of the level files, and in brackets what --level takes: counted from 0
        print("%c%02d_%d (--level %d %d %d) game %d: %s" % (65 + world, course + 1, room + 1, world, course, room, game, text), flush=True)
        not_played += "difference" not in text
        wrong += "difference" in text
        stops += "STOPS" in text
good = games > 0 and wrong == 0 and not_played == 0
print("%d players, %s: %d rooms, %d games, %d with a difference, %d of them stop online, %d not played, %d s: %s" % (
    PLAYERS, "one picture" if SHARED else "a camera each", len(ROOMS), games, wrong, stops, not_played, time.time() - began, "the same everywhere" if good else "NOT THE SAME"))
sys.exit(not good)
