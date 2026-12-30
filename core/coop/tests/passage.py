"""passage.py coop_test.exe rom.nds game.sav BUTTONS: the passage from the first to the second part of the second room of 2-3 (B03_2), for two players with a camera each.

It let one player through and was used up: the other one ran against the end of the room for good (up to 1.0.95). Here the room begins just before it, in a copy of the
game that is deleted afterwards. Both have to arrive, together and one after the other, and both PCs have to see the same."""
import os
import re
import struct
import subprocess
import sys
import tempfile

EXE, ROM, SAVE, START = map(os.path.abspath, sys.argv[1:5])
QUIET = getattr(subprocess, "CREATE_NO_WINDOW", 0) | getattr(subprocess, "BELOW_NORMAL_PRIORITY_CLASS", 0)
bad = 0


def file_place(rom, wanted):
    names, fat = struct.unpack_from("<I4xI", rom, 0x40)

    def walk(folder, path):
        at, number = struct.unpack_from("<IH", rom, names + (folder & 0xfff) * 8)
        at += names
        while rom[at]:
            size = rom[at] & 127
            name = path + rom[at + 1:at + 1 + size].decode("latin1")
            deeper, at = rom[at] & 128, at + 1 + size
            if deeper:
                found = walk(struct.unpack_from("<H", rom, at)[0], name + "/")
                at += 2
                if found is not None:
                    return found
            elif name == wanted:
                return number
            else:
                number += 1
        return None
    return struct.unpack_from("<I", rom, fat + walk(0xf000, "") * 8)[0]


def play(folder, late, view):
    log = os.path.join(folder, "h%d.txt" % view)
    line = [EXE, os.path.join(folder, "game.nds"), "--mode", "campaign", "--players", "2", "--start", "map", "--continue", "--save", SAVE, "--level", "1", "2", "1",
            "--steps", "1300", "--no-draw", "--power", "1", "--view", str(view), "--hash-log", log, "--numbers", "-7", "--own-camera"]
    for player in range(2):
        line += ["--p", os.path.join(folder, "late.txt" if late == player else "right.txt")]
    out = subprocess.run(line, capture_output=True, text=True, errors="replace", creationflags=QUIET, timeout=200).stdout
    most = {1: 0, 2: 0}
    for player, x in re.findall(r"^step \d+ player (\d): +x (-?\d+) ", out, re.M):
        most[int(player)] = max(most[int(player)], int(x) >> 12)
    with open(log) as f:
        return f.read(), most


with tempfile.TemporaryDirectory() as folder:
    with open(ROM, "rb") as f:
        rom = bytearray(f.read())
    course = file_place(rom, "course/B03_2.bin")
    struct.pack_into("<HH", rom, course + struct.unpack_from("<I", rom, course + 5 * 8)[0], 1360, 1248)      # its first entrance
    with open(os.path.join(folder, "game.nds"), "wb") as f:
        f.write(rom)
    with open(START) as f:
        begin = "\n".join(s for s in f.read().split("\n") if not s.startswith("@3"))
    for name, first in (("right", 60), ("late", 400)):
        with open(os.path.join(folder, name + ".txt"), "w") as f:
            f.write(begin + "\n@3 %d 4000 RIGHT+Y\n" % first)
    for late, what in ((-1, "together"), (1, "player 2 later"), (0, "player 1 later")):
        logs, most = zip(*(play(folder, late, view) for view in (0, 1)))
        ok = logs[0] == logs[1] and all(x > 2000 for m in most for x in m.values())
        bad += not ok
        print("%s: player 1 comes to %d, player 2 to %d, %s" % (what, most[0][1], most[0][2], "the same on both PCs" if logs[0] == logs[1] else "NOT THE SAME"), flush=True)
print("passage:", "good" if not bad else "%d BAD" % bad)
sys.exit(bad != 0)
