"""goal_there.py coop_test.exe ROM SAVE BUTTONS: 1-4, one player is taken far ahead in one go and then walks to the end, the others are fetched. The pole has to be
there and end the level, with one picture or a camera each, two to four players, whoever it is. Last line: "goal: good" or "goal: BAD".

Only the outermost column of a picture is looked at for new things, so whatever lay in between was never made when a picture jumped: they ran past the place of
the pole (reports of 31 Dec 2026). With one picture for two, everything in it even counted as "the other one makes it"."""
import os, re, subprocess, sys
from concurrent.futures import ThreadPoolExecutor

EXE, ROM, SAVE, START = map(os.path.abspath, sys.argv[1:5])
JOBS = [(2, 0, 1), (2, 1, 1), (2, 1, 2), (3, 1, 1), (3, 1, 3), (4, 0, 1), (4, 1, 4)]      # players, a camera each, who walks


def one(job):
    players, own, who = job
    line = [EXE, ROM, "--mode", "campaign", "--players", str(players), "--start", "map", "--continue", "--save", SAVE, "--level", "0", "3", "0", "--p", START, "--no-draw", "--put", "3420", "440",
            "30", "200", "--put-speed", "60", "--put-who", str(who), "--bot", "15", "--steps", "1000", "--objects", "600"] + (["--own-camera"] if own else [])
    text = subprocess.run(line, capture_output=True, text=True, creationflags=0x08004000, timeout=200).stdout
    return job, re.search(r"^\d+ kind 36 ", text, re.M) is not None


with ThreadPoolExecutor(4) as pool: bad = [job for job, there in pool.map(one, JOBS) if not there]
for players, own, who in bad: print("%d players, %s, player %d: no pole" % (players, "a camera each" if own else "one picture", who))
print("goal:", "BAD" if bad else "good")
