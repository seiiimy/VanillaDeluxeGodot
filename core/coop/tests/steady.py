"""steady.py coop_test.exe rom.nds game.sav [BUTTONS [SEED]]: does the shared picture tremble while it is farther back? Two to four players press random buttons in
six levels. Counted is every place where one of the four edges of the picture gets faster and slower in turn, three times in a row, by 0.1 dot or more.
A player who bumps into something or is fetched makes one or two of them; a picture that trembles makes hundreds (1.0.94: 558 in these games).
BUTTONS: a file for coop_test --p that starts the level. SEED: other games, an odd one in six other levels."""
import os
import re
import subprocess
import sys
from concurrent.futures import ThreadPoolExecutor

EXE, ROM, SAVE = map(os.path.abspath, sys.argv[1:4])
QUIET = getattr(subprocess, "CREATE_NO_WINDOW", 0) | getattr(subprocess, "BELOW_NORMAL_PRIORITY_CLASS", 0)
START = ["--p", sys.argv[4]] if len(sys.argv) > 4 else []
SEED = int(sys.argv[5]) if len(sys.argv) > 5 else 0
MOST = 0
LEVELS = (("0 0 0", "0 1 0", "0 4 0", "1 0 0", "3 0 0", "7 1 0"), ("0 2 0", "1 1 0", "2 0 0", "4 0 0", "5 0 0", "6 0 0"))[SEED % 2]
EDGES = {"left": lambda v: v[0], "right": lambda v: v[0] + v[2], "top": lambda v: v[1], "bottom": lambda v: v[1] + v[3]}
GAMES = [(n, level, how) for level in LEVELS
         for n, how in ((2, ["--mash", str(SEED * 10 + 5)]), (3, ["--mash", str(SEED * 10 + 6)]), (4, ["--mash", str(SEED * 10 + 7)]), (2, ["--bot", "1"] if SEED < 2 else ["--bot", "2"]))]


def play(game):
    n, level, how = game
    out = subprocess.run([EXE, ROM, "--mode", "campaign", "--players", str(n), "--start", "map", "--continue", "--save", SAVE, "--level", *level.split(),
                          "--steps", "1300", "--no-draw", *START, "--numbers", "-7", *how], capture_output=True, text=True, errors="replace", timeout=300, creationflags=QUIET).stdout
    line = r"step (\d+) player 1: .*? left (\S+) top (\S+) wide (\S+) high (\S+) zoom (\S+)"
    back = {int(m[1]): [int(m[i]) for i in range(2, 6)] for m in re.finditer(line, out) if int(m[6]) > 0x1000}
    places = []
    for name, edge in EDGES.items():
        row = last = 0
        for s in sorted(back):
            if s - 1 not in back or s + 1 not in back:
                row = 0
                continue
            change = (edge(back[s + 1]) - 2 * edge(back[s]) + edge(back[s - 1])) / 4096
            row = row + 1 if abs(change) >= 0.1 and change * last < 0 else 0
            last = change if abs(change) >= 0.1 else 0
            if row == 2:
                places.append((name, s))
    return len(back), places


with ThreadPoolExecutor(4) as pool:
    results = list(pool.map(play, GAMES))
steps, places = sum(r[0] for r in results), sum(len(r[1]) for r in results)
for game, (n, found) in zip(GAMES, results):
    if found:
        print(*game[:2], *game[2], n, "steps farther back:", *found[:8])
good = steps > 2000 and places <= MOST
print(f"{steps} steps farther back, trembles at {places} places: {'steady' if good else 'NOT STEADY'}")
sys.exit(not good)
