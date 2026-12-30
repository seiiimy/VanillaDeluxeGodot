"""Continue a private four-seat controller trace with native lookahead or replay it unchanged."""
import argparse
import itertools
import json
import time
import os
import re
from pathlib import Path
import subprocess

BUTTONS = "A B SELECT START RIGHT LEFT UP DOWN R L X Y".split()


def valid_input(mask, limit=4096):
    # Test trace mirrors the net hand. Bit 15 adds unsigned X and Y bytes.
    return (0 <= mask < limit or
            (0 <= mask < (192 << 24) and bool(mask & 0x8000) and (mask & 0x7fff) < limit))


def write_inputs(rows, out):
    for seat, masks in enumerate(zip(*rows)):
        tick = 0
        with (out / f"p{seat}.txt").open("x", encoding="ascii") as pad:
            for mask, group in itertools.groupby(masks):
                end = tick + len(list(group))
                keys = "+".join(key for i, key in enumerate(BUTTONS) if mask & (1 << i))
                if mask & 0x8000:
                    keys += ("+" if keys else "") + f"TOUCH:{mask >> 16 & 255},{mask >> 24}"
                if keys:
                    print(tick, end - 1, keys, file=pad)
                tick = end


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    for name in ("image", "story", "trace", "out"):
        parser.add_argument(name, type=Path)
    parser.add_argument("--core", type=Path, default=Path(__file__).resolve().parents[1]/"core/build/coop_test.exe")
    parser.add_argument("--start", type=int, help="Replace inputs from this frame with a search")
    strategy = parser.add_mutually_exclusive_group()
    strategy.add_argument("--sprint", action="store_true", help="Stop comparing once the group is running freely")
    strategy.add_argument("--climb", action="store_true", help="Prefer height and try direction changes")
    strategy.add_argument("--chase", action="store_true", help="Try braking and delayed jumps in scrolling rooms")
    strategy.add_argument("--platforms", action="store_true", help="Plan through landings and enemy bounces")
    strategy.add_argument("--adaptive", action="store_true",
                          help="Fast horizontal search. Save a partial trace on stalled progress.")
    strategy.add_argument("--land", action="append", type=int, nargs=3, metavar=("SLOT", "X", "Y"),
                          help="Aim one jump at a platform in screen pixels. Repeat for a sequence.")
    parser.add_argument("--steps", type=int)
    parser.add_argument("--main-shots", action="store_true", help="Capture the gameplay framebuffer only")
    parser.add_argument("--shot-only", action="store_true", help="Render only the listed frames on a diagnostic replay")
    parser.add_argument("--shot", type=int, action="append",
                        help="Save both internal buffers before the game UI applies the player layout")
    exits = parser.add_mutually_exclusive_group()
    exits.add_argument("--secret", type=int, metavar="CELL", help="Require the secret exit instead")
    parser.add_argument("--coins", type=int, choices=range(8), default=0, help="Required earned coin bits")
    exits.add_argument("--normal", type=int, metavar="CELL",
                        help="Assert an earned normal exit for world*25+node and write the change list")
    args = parser.parse_args()
    cell = args.normal if args.secret is None else args.secret
    required = (8 if args.secret is None else 16) | args.coins
    if args.coins and cell is None:
        parser.error("Select the required exit when verifying coins")
    if cell is not None and (args.start is not None or not 0 <= cell < 200):
        parser.error("Only certify a fresh controller replay for a valid course cell")
    rows = [list(map(int, row.split())) for row in args.trace.read_text().splitlines()]
    if not rows or any(len(row) != 4 or any(not valid_input(x) for x in row) for row in rows):
        parser.error("Expected four DS pad masks per line")
    steps = args.steps or len(rows)
    start = args.start
    if start is not None and (not 0 < start <= len(rows) or start >= steps or args.shot):
        parser.error("Search needs a valid prefix and a later end. Render shots on a separate replay.")
    if (args.sprint or args.climb or args.platforms or args.adaptive or args.chase or args.land) and start is None:
        parser.error("Search strategies require --start")
    if start is None and steps > len(rows):
        parser.error("Missing input for replay")
    out = args.out
    out.mkdir(parents=True, exist_ok=False)
    write_inputs(rows[:start], out)
    cmd = [args.core, args.image, "--mode", "campaign", "--story", "--save", args.story,
           "--start", "map", "--players", "4", "--steps", str(steps), "--log", "15",
           "--pad-out", out/"inputs.txt", "--story-out", out/"snapshot.bin"]
    for i in range(4):
        cmd += ["--p", out/f"p{i}.txt"]
    if args.climb:
        cmd.append("--climb")
    if args.sprint:
        cmd.append("--sprint")
    if args.chase:
        cmd.append("--chase")
    if args.platforms:
        cmd.append("--platforms")
    if args.adaptive:
        cmd.append("--adaptive")
    for slot, x, y in args.land or []:
        cmd += ["--land", str(slot), str(x), str(y)]
    if not args.shot:
        cmd.append("--no-draw")
    elif args.shot_only:
        cmd.append("--shot-only")
    if args.main_shots:
        cmd.append('--main-shots')
    for t in args.shot or []:
        cmd += ["--shot", str(t), out/f"{t}.bmp"]
    if start is not None:
        cmd += ["--search-from", str(start)]
    begin = time.perf_counter()
    with (out/"run.txt").open("xb") as log:
        subprocess.run(cmd, stdout=log, stderr=subprocess.STDOUT, check=True, timeout=1800,
                       env=dict(os.environ, VD_NO_USB="1", VD_MUTE="1", SDL_AUDIODRIVER="dummy"),
                       creationflags=0x08004000 if os.name == "nt" else 0)
    elapsed = time.perf_counter() - begin
    result = (out/"run.txt").read_text(errors="replace")
    stall = re.search(r"^stalled: step (\d+) last progress (\d+) x (-?\d+)$", result, re.M)
    if stall and args.adaptive:
        stop = int(stall[1])
        if not start <= stop < steps or f"end: step {stop} " not in result:
            raise RuntimeError("Invalid stall checkpoint")
        steps = stop
    actual = [list(map(int, r.split())) for r in (out/"inputs.txt").read_text().splitlines()]
    limit = start if start is not None else steps
    if len(actual) != steps or actual[:limit] != rows[:limit]:
        raise RuntimeError("Controller replay diverged")
    print(f"Native run: {steps} ticks in {elapsed:.3f}s")
    entered = False
    finale = args.normal == 187  # H12_1 closes at the save prompt after the playable credits.
    milestones = iter((173, 174, 173, 175, 184, 140))
    pending = next(milestones)
    victory = rescued = False
    frame = {}
    for line in result.splitlines():
        if line.startswith("step ") and " {" in line:
            frame = json.loads(line[line.index("{"):])
            if frame["kind"] == 3:
                if frame["world"] * 25 + frame["level"] == cell and frame.get("newer"):
                    entered |= sorted(p["slot"] for p in frame["players"]) == [0, 1, 2, 3]
                if finale and entered and frame.get("newer"):
                    room = frame["course"][-1]
                    if room == pending:
                        pending = next(milestones, None)
                    if room == 175 and pending == 184 and frame.get("final", [0])[0] == 9:
                        victory = True
                    if room == 184 and victory and int(frame["event_flags"], 16) & 1:
                        rescued = True
            if frame["kind"] == 3 and frame["frame"] % 150 == 1:
                print(frame["frame"], frame["course"], [(p["slot"],p["x"]//4096,-p["y"]//4096)
                      for p in frame["players"] if p["plays"]])
        elif line.startswith(("confirmed map", "earned world", "end:", "platform search:", "stalled:")):
            print(line)
    if cell is not None:
        world, node = divmod(cell, 25)
        match = re.search(rf"earned world {world} node {node} mask ([0-9a-fA-F]+)", result)
        end_scene = 12 if finale else 9
        if finale and not (victory and rescued and pending is None):
            raise RuntimeError("Missing castle route, completed battle, rescue switch or playable credits")
        if not (entered and match and int(match[1], 16) & required == required and frame.get("kind") == end_scene
                and f"end: step {steps} scene {end_scene} " in result):
            raise RuntimeError("Missing four-seat entrance, earned exit, required coins or expected end scene")
        with (out/"changes.txt").open("x", encoding="ascii") as file:
            print("# Frame then four controller masks. Hold until next change.", file=file)
            for i, row in enumerate(actual):
                if not i or row != actual[i - 1]:
                    print(i, *row, file=file)
            print(steps, "END", file=file)
    print("Search candidate only" if start is not None else "Replayed every supplied input")


if __name__ == "__main__":
    main()
