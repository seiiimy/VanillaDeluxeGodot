"""all_there.py coop_test.exe rom.nds game.sav BUTTONS: with a camera each, is everything there for everyone? In every course and room.

One player flies through the room from one end to the other, the others stay where the level begins. Whatever the level list has on the way must be made,
no matter how many play and which of them it is. Compared with two players, of whom the first or the second one flies. Last line: "all there: good" or "all there: BAD".

1.0.99 had a camera each for three and four, but made only what the first player came to: flags, platforms, star coins and bridges were missing for all
(reports of 31 Dec 2026). every_course.py had found no difference, because they were missing in the same way on every PC.

Settings by the environment: WORKERS, ONLY ("0,3 0,4": these courses), PART ("1/3": every third room)."""
import os, re, subprocess, sys
from concurrent.futures import ThreadPoolExecutor

EXE, ROM, SAVE, START = map(os.path.abspath, sys.argv[1:5])
QUIET = getattr(subprocess, "CREATE_NO_WINDOW", 0) | getattr(subprocess, "BELOW_NORMAL_PRIORITY_CLASS", 0)
FILES = open(ROM, "rb").read()
ROOMS = [(w, c, r) for r in range(3) for w in range(8) for c in range(20) if b"%c%02d_%d.bin" % (65 + w, c + 1, r + 1) in FILES]
if os.environ.get("ONLY"): ROOMS = [r for r in ROOMS if r[:2] in [tuple(map(int, x.split(","))) for x in os.environ["ONLY"].split()]]
if os.environ.get("PART"): ROOMS = ROOMS[int(os.environ["PART"].split("/")[0]) - 1::int(os.environ["PART"].split("/")[1])]


def run(room, players, who, *more):
    line = [EXE, ROM, "--mode", "campaign", "--players", str(players), "--own-camera", "--start", "map", "--continue", "--save", SAVE, "--level", *map(str, room),
            "--no-draw", "--p", START, *more]
    return subprocess.run(line, capture_output=True, text=True, creationflags=QUIET, timeout=300).stdout


def things(room, players, who, y):
    found = re.search(r"^created:(.*)$", run(room, players, who, "--put", "8100", str(y), "30", "1100", "--put-who", str(who), "--steps", "1650", "--created"), re.M)
    return set(found[1].split()) if found else None


def one(room):
    at = re.findall(r"^step \d+ player 2: x (-?\d+) y (-?\d+)", run(room, 2, 2, "--steps", "700", "--numbers", "-7"), re.M)
    if not at: return room, None, ["no level"]
    y = -int(at[-1][1]) >> 12
    usual = {1: things(room, 2, 1, y), 2: things(room, 2, 2, y)}
    bad = []
    for players, who in ((3, 1), (3, 2), (3, 3), (4, 3), (4, 4)):
        got, want = things(room, players, who, y), usual[min(who, 2)]
        if got is None or want is None: bad.append("%d players: no answer" % players)
        elif want - got: bad.append("%d players, player %d flies: %d of %d missing %s" % (players, who, len(want - got), len(want), " ".join(sorted(want - got)[:5])))
    return room, want, bad


with ThreadPoolExecutor(int(os.environ.get("WORKERS", "6"))) as pool:
    wrong = things_seen = 0
    for room, want, bad in pool.map(one, ROOMS):
        things_seen += len(want or ())
        if bad:
            wrong += 1
            print("%c%02d_%d: " % (65 + room[0], room[1] + 1, room[2] + 1) + " | ".join(bad), flush=True)
print("%d rooms, %d things on the way, %d rooms where something is missing" % (len(ROOMS), things_seen, wrong))
print("all there:", "BAD" if wrong or not things_seen else "good")
