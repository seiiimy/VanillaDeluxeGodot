"""over_pole.py coop_test.exe ROM SAVE BUTTONS: 1-1, player 1 takes the flag while player 2 is above the pole. He may not hold on to the air over its top
(up to 1.0.991 he did, 29 dots above it: report of 1 Jan 2027). Last line: "pole: good" or "pole: BAD"."""
import os, re, subprocess, sys
from concurrent.futures import ThreadPoolExecutor

EXE, ROM, SAVE, START = map(os.path.abspath, sys.argv[1:5])
POLE, TOP, TAKES = 4032, -320, "41"           # the pole of 1-1, where one hangs at its top, and the movement of taking hold


def one(high):
    name = os.path.abspath("pole_%d_%d.txt" % (os.getpid(), high))
    with open(name, "w") as f: f.write(open(START).read().rstrip("\n") + "\n@3 430 900 RIGHT+Y\n@3 440 443 A\n@3 470 474 A\n@3 500 504 A\n")
    line = [EXE, ROM, "--mode", "campaign", "--players", "2", "--start", "map", "--continue", "--save", SAVE, "--level", "0", "0", "0", "--p", name, "--no-draw", "--put-who", "2",
            "--put", "3950", "300", "30", "360", "--put", str(POLE), str(high), "360", "620", "--put-speed", "60", "--steps", "1300"]
    text = subprocess.run(line + ["--numbers", "-7"], capture_output=True, text=True, creationflags=0x08000000, timeout=200).stdout
    os.remove(name)
    hold = {int(p): int(y) >> 12 for p, y in reversed(re.findall(r"^step \d+ player (\d): x -?\d+ y (-?\d+).*? anim %s " % TAKES, text, re.M))}
    return high, hold


bad = 0
with ThreadPoolExecutor(3) as pool:
    for high, hold in pool.map(one, (260, 290, 320)):
        good = 1 in hold and 2 in hold and hold[2] <= TOP
        bad += not good
        print("%d: takes hold at %s, top %d: %s" % (high, hold, TOP, "ok" if good else "WRONG"))
print("pole:", "BAD" if bad else "good")
