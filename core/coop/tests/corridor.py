"""corridor.py coop_test.exe rom.nds game.sav BUTTONS: the corridor in Bowser's castle at the end of World 8 (H12_2) that leads back whoever takes a wrong way, for several players.

One player is led along the wrong way, past its end. Every PC has to see him go back, and with one picture everybody has to stay in it. Up to 30 Dec 2026
only the PC that showed the player sent him back, and online play stopped there. Random games come here in one of about 1400."""
import os
import re
import subprocess
import sys
import tempfile

EXE, ROM, SAVE, START = map(os.path.abspath, sys.argv[1:5])
QUIET = getattr(subprocess, "CREATE_NO_WINDOW", 0) | getattr(subprocess, "BELOW_NORMAL_PRIORITY_CLASS", 0)
END, LENGTH = 912, 512            # where the corridor ends, and how far it leads back
bad = together = 0


def play(folder, players, shared, who, view):
    log = os.path.join(folder, "h%d.txt" % view)
    line = [EXE, ROM, "--mode", "campaign", "--players", str(players), "--start", "map", "--continue", "--save", SAVE, "--level", "7", "11", "1",
            "--steps", "1500", "--no-draw", "--power", "1", "--put", "655", "385", "20", "60", "--put-speed", "99", "--put-who", str(who),
            "--view", str(view), "--hash-log", log, "--numbers", "-7"] + ([] if shared else ["--own-camera"])
    for player in range(players):
        line += ["--p", os.path.join(folder, "right.txt") if player == who or shared else START]
    out = subprocess.run(line, capture_output=True, text=True, errors="replace", creationflags=QUIET, timeout=200).stdout
    places = {}
    for step, player, x, rest in re.findall(r"^step (\d+) player (\d): .*?\bx (-?\d+) (.*)$", out, re.M):
        left = re.search(r"\bleft (-?\d+)", rest)
        zoom = re.search(r"\bzoom (-?\d+)", rest)
        places.setdefault(int(step), {})[int(player)] = (int(x) / 4096, int(left[1]) / 4096, 256 * int(zoom[1]) / 4096)
    with open(log) as f:
        return f.read(), places


with tempfile.TemporaryDirectory() as folder:
    with open(START) as f, open(os.path.join(folder, "right.txt"), "w") as g:      # put down at the fork, on the upper way, he runs to the right and jumps
        g.write(f.read() + "\n@3 61 1400 RIGHT\n" + "".join("@3 %d %d A\n" % (s, s + 12) for s in range(110, 1400, 50)))
    for players, shared in ((2, False), (2, True), (3, True), (4, True)):
        for who in range(players):
            logs, places = zip(*(play(folder, players, shared, who, view) for view in (0, players - 1)))
            steps = sorted(places[0])
            # the whole length at once. Somebody who is fetched by the others comes from anywhere
            back = [s for s, t in zip(steps[1:], steps) for a, b in [(places[0][t].get(who + 1), places[0][s].get(who + 1))] if a and b and abs(a[0] - b[0] - LENGTH) < 9]
            outside = [s for s in back if shared and any(not -40 < x - left < places[0][s][1][2] + 40 for x, left, wide in places[0][s].values())]
            together += len(back) if shared else 0       # there the middle of all counts: it can also take the right way, or all fall down
            ok = logs[0] == logs[1] and (len(back) > 0 or shared) and not outside
            bad += not ok
            print("%d players, %s, player %d leads: went back %d times, %s%s" % (players, "one picture" if shared else "a camera each", who + 1, len(back),
                  "the same on both PCs" if logs[0] == logs[1] else "NOT THE SAME", ", SOMEBODY OUTSIDE in step %s" % outside[0] if outside else ""), flush=True)
bad += together < 4
print("corridor: with one picture all went back together %d times," % together, "good" if not bad else "%d BAD" % bad)
sys.exit(bad != 0)
