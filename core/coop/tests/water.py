"""Water with a camera each: the flooded room of 2-3 (B03_2). Player 1 leaves it, a switch raises its water, player 2 stays, player 1 comes back.

    py -3.12 water.py coop_test.exe ROM SAVE      last line: "water: good" or "water: BAD"

Up to 1.0.98 the whole game had one height, the one of the first player: he swam in the dry room, and player 2 swam without any water in his picture.
"""
import os, re, struct, subprocess, sys, tempfile

EXE, ROM, SAVE = map(os.path.abspath, sys.argv[1:4])
QUIET = 0x08000000
folder = tempfile.mkdtemp()
rom = bytearray(open(ROM, "rb").read())
names, fat = struct.unpack_from("<I4xI", rom, 0x40)


def number(folder_id, path, wanted):
    at, first = struct.unpack_from("<IH", rom, names + (folder_id & 0xfff) * 8)
    at += names
    while rom[at]:
        size = rom[at] & 127
        name, deeper = path + rom[at + 1:at + 1 + size].decode("latin1"), rom[at] & 128
        at += 1 + size
        if deeper:
            found = number(struct.unpack_from("<H", rom, at)[0], name + "/", wanted)
            if found is not None: return found
            at += 2
        elif name == wanted: return first
        else: first += 1


course = struct.unpack_from("<I", rom, fat + number(0xf000, "", "course/B03_2.bin") * 8)[0]
door = course + struct.unpack_from("<I", rom, course + 5 * 8)[0]
struct.pack_into("<HH", rom, door, 2620, 500)    # the first entrance lies in the flooded room, close to its right end
rom[door + 18] = 1
game = os.path.join(folder, "game.nds")
open(game, "wb").write(rom)
begin = "0 0 A\n46 54 RIGHT\n95 100 A\n180 186 A\n270 276 A\n"
for name, more in (("goes", "420 3000 RIGHT\n"), ("stays", "")): open(os.path.join(folder, name), "w").write(begin + more)
base = [EXE, game, "--mode", "campaign", "--players", "2", "--own-camera", "--start", "map", "--continue", "--save", SAVE, "--level", "1", "2", "1", "--no-draw", "--flag", "480", "48",
        "--p", os.path.join(folder, "goes"), "--p", os.path.join(folder, "stays"), "--steps", "1500"]
bad, logs = [], []
for view in (0, 1):
    log = os.path.join(folder, "h%d" % view)
    text = subprocess.run(base + ["--view", str(view), "--hash-log", log, "--numbers", "-7"], capture_output=True, text=True, creationflags=QUIET, timeout=200).stdout
    logs.append(open(log).read())
    rooms = {1: set(), 2: set()}
    for m in re.finditer(r"^step (\d+) player (\d): .* rect (\d+) .* water (-?\d+) surface", text, re.M):
        step, player, room, height = int(m[1]), int(m[2]), int(m[3]), -int(m[4]) >> 12
        rooms[player].add(room)
        if step < 560: continue                         # 672 dots down before the switch, 448 after it. No water: 4096
        if room == 1 and not 448 <= height <= 672: bad.append("step %d, player %d: no water in the flooded room (%d)" % (step, player, height))
        if room != 1 and height != 4096: bad.append("step %d, player %d: water in a dry room (%d)" % (step, player, height))
    if rooms != {1: {1, 2}, 2: {1}}: bad.append("they were in the rooms %s" % rooms)
if logs[0] != logs[1]: bad.append("the two PCs differ")
back = subprocess.run(base + ["--rollback", "8"], capture_output=True, text=True, creationflags=QUIET, timeout=300).stdout.strip().split("\n")[-1]
if ", 0 bad rollbacks" not in back: bad.append(back)
print("\n".join(bad[:6]))
print("water:", "BAD" if bad else "good")
