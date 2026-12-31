"""The last castle (World 8): a switch turns the room over. Both PCs have to play the same game then, with a camera for each player and with one picture for all,
whether the other player stands beside the first, somewhere else in the room or in another room. Online the game ended there every time (30 Dec 2026).

    py -3.12 turned.py coop_test.exe ROM SAVE      SAVE: with World 8 open. Last line: "turned over: good" or "turned over: BAD"
"""
import os, re, subprocess, sys, tempfile
from concurrent.futures import ThreadPoolExecutor

EXE, ROM, SAVE = map(os.path.abspath, sys.argv[1:4])
QUIET = getattr(subprocess, "CREATE_NO_WINDOW", 0)
START = "0 0 A\n46 54 RIGHT\n95 100 A\n180 186 A\n270 276 A\n"
HIT = START + "1870 1922 RIGHT\n1960 1990 A\n"             # player 1 hits the brick with the switch, then he is set down on it (--put)
SECOND = {"beside him": "", "elsewhere in the room": "1870 1960 RIGHT\n1970 2300 RIGHT+A\n", "in another room": "1900 1912 UP\n1960 1972 UP\n"}


def play(folder, name, second, more, extra, view, back):
    first, other, log = (os.path.join(folder, "%s_%d_%d.%s" % (name, view, back, e)) for e in ("a", "b", "log"))
    open(first, "w").write(HIT), open(other, "w").write(second)
    command = [EXE, ROM, "--mode", "campaign", "--start", "map", "--continue", "--save", SAVE, "--level", "7", "11", "0", "--tour", "2,0", "--stay", "700", "--turn", "99999", "--p", first, "--p", other, *more,
               "--put", "330", "620", "1360", "1440", "--put", "264", "636", "1441", "1470", "--steps", "2400", "--no-draw", "--view", str(view)]
    command += ["--rollback", "8", "--from", "2050"] if back else ["--hash-log", log]
    text = subprocess.run(command, capture_output=True, text=True, creationflags=QUIET, timeout=300).stdout
    return text, open(log).read().split("\n") if not back else []


def job(j):
    folder, n, where, more = j
    bad = []
    runs = [play(folder, "g%d" % n, SECOND[where], more, None, v, 0) for v in (0, 1)]
    if "is turned over" not in runs[0][0]: bad.append("the room did not turn")
    different = [a.split()[0] for a, b in zip(runs[0][1], runs[1][1]) if a != b]
    if different or len(runs[0][1]) != len(runs[1][1]) or len(runs[0][1]) < 2000: bad.append("%d steps differ, from %s on" % (len(different), different[:1]))
    for v in (0, 1):
        end = play(folder, "g%d" % n, SECOND[where], more, None, v, 1)[0].strip().split("\n")[-1]
        if ", 0 bad rollbacks" not in end: bad.append("view %d: %s" % (v, end))
    return where, more, bad


with tempfile.TemporaryDirectory() as folder, ThreadPoolExecutor(3) as pool:
    jobs = [(folder, n, where, more) for n, (where, more) in enumerate([(w, m) for m in (["--players", "2", "--own-camera"], ["--players", "2"]) for w in SECOND if len(m) == 3 or w != "in another room"])]      # with one picture all go through a door together
    results = list(pool.map(job, jobs))
for where, more, bad in results: print("the other one", where, *more, ":", "; ".join(bad) or "ok")
print("turned over:", "BAD" if any(r[2] for r in results) else "good")
