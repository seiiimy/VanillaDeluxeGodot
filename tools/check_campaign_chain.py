"""Replay the recorded four-controller campaign from a blank save, without course overrides.

Supply the private mounted campaign and a fresh output directory. Each process
boots from the preceding confirmed native story, exactly as a guest would.
This local test is separate from the four-process network test.
"""
import argparse
import hashlib
import json
import os
from pathlib import Path
import runpy
import shutil
import subprocess
import sys
import tempfile

TOOLS = Path(__file__).resolve().parent
story = runpy.run_path(str(TOOLS / "check_coop_story.py"))
COURSES = runpy.run_path(str(TOOLS / "check_campaign_matrix.py"))["COURSES"]


def check_ghost_exit(levels, observations):
    # Only the normal door path returns from the second room for the upper staircase.
    if levels != [99, 100, 99, 101]:
        raise RuntimeError("5-Ghost House missed the normal door route")
    if not any(room == 99 and flags & 0x7fff == 0x7fff for room, flags in observations):
        raise RuntimeError("5-Ghost House missed the timed switch sequence")
    if not any(room == 99 and flags & 0x400c000 == 0x400c000 for room, flags in observations):
        raise RuntimeError("5-Ghost House missed the upper staircase switches")
    if not any(room == 101 and flags & (3 << 53) == 3 << 53 for room, flags in observations):
        raise RuntimeError("5-Ghost House missed the final room switches")


def check_four_castle(route, levels, submerged_gate, castle_end):
    if route in ("D10_1", "D10_1_shortcut"):
        if levels != [85, 128, 181, 85, 128, 86] or not submerged_gate or not castle_end:
            raise RuntimeError("4-Castle needs the underwater gate, six room visits and four-player final room")


def guest_copy(snapshot):
    # Match StoryProgress.receive and SaveVault.put_block. Only the 584 bytes
    # published by the native map are transferred. Do not carry the host chip.
    if len(snapshot) != 8192 or snapshot[2304:2309] != b"VDN1\x01":
        raise ValueError("No confirmed network story")
    data = snapshot[2560:3144]
    if not (data[4] & 1):
        raise ValueError("Map has not published a playable file")
    magic = b"Mario2d\0"
    checksum = sum(magic)
    for b in data:
        checksum = (((checksum << 1) & 65535) | (checksum >> 15)) ^ b
    block = checksum.to_bytes(2, "little") + magic + data
    chip = bytearray(b"\xff" * 8192)
    for offset in (256, 4352):
        chip[offset:offset + len(block)] = block
    if story["story_block"](chip) != data:
        raise RuntimeError("Unexpected guest data")
    return bytes(chip)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("image", type=Path)
    parser.add_argument("out", type=Path)
    parser.add_argument("--through", default="A08_1", help="Last recorded primary course")
    parser.add_argument("--omit", action="append", default=[], metavar="COURSE",
                        help="Take another map branch without playing this node. No credit is granted.")
    parser.add_argument("--resume", action="store_true",
                        help="Extend a prior ledger. Verify its traces and saves without counting a fresh test.")
    parser.add_argument("--take", action="append", default=[], metavar="ROUTE",
                        help="Use one alternate route, e.g. A02_1_secret, A03_1_coins12 or B03_1_coins12_secret")
    parser.add_argument("--world1-side", action="store_true",
                        help="Play 1-A before the castle using the five-coin gate")
    parser.add_argument("--world2-cannon", action="store_true",
                        help="Continue after the 2-A secret via the actual World 5 cannon flight")
    parser.add_argument("--world5-cannon", action="store_true",
                        help="Use the secret exit from 5-Ghost House to take the World 6 cannon")
    parser.add_argument("--world6-side", action="store_true",
                        help="Enter World 6 through the five-coin gate to 6-A, then play 6-2")
    args = parser.parse_args()
    itinerary = list(COURSES)
    if args.world1_side:
        side = next(row for row in itinerary if row[-1] == "A06_1")
        itinerary.remove(side)
        castle = next(i for i, row in enumerate(itinerary) if row[-1] == "A08_1")
        itinerary.insert(castle, side)
    if args.world5_cannon:
        index = next(i for i, row in enumerate(itinerary) if row[-1] == "E08_1")
        itinerary = itinerary[:index+1] + [(5, 20, 11, 106, 16, "E11_1")] + [
            row for row in itinerary if row[0] >= 6]
    if args.world6_side:
        side = next(row for row in itinerary if row[-1] == "F07_1")
        itinerary = [side if row[-1] == "F01_1" else row for row in itinerary if row != side]
    identifiers = [row[-1] for row in itinerary]
    if args.through not in identifiers:
        parser.error("Unknown course")
    routes = itinerary[:identifiers.index(args.through) + 1]
    if not set(args.omit) <= {c[-1] for c in routes[1:-1]}:
        parser.error("Omit only intermediate nodes on this itinerary")
    routes = [c for c in routes if c[-1] not in args.omit]
    choices = {}
    for route in args.take:
        area, _, suffix = route.rpartition("_")
        if suffix == "secret" and "_coins" in area:
            area, _, suffix = area.rpartition("_")
        if area in choices or area not in [c[-1] for c in routes] or not (
                suffix in ("secret", "after9", "shortcut") or suffix.startswith("coins") and suffix[5:] in ("1","2","3","12","13","23","123")):
            parser.error(f"Invalid or duplicate route {route}")
        choices[area] = route
    if args.world2_cannon:
        if choices.get("B07_1") != "B07_1_secret" or not any(row[-1] == "E01_1" for row in routes):
            parser.error("The cannon needs the 2-A secret and a destination in World 5 or later")
        routes = [row for row in routes if row[0] <= 2] + [(2, 13, 10, 43, 16, "B10_1")] + [
            row for row in routes if row[0] >= 5]
        choices["B10_1"] = "B10_1_warp"
    if args.world5_cannon:
        if choices.get("E08_1") != "E08_1_secret" or not any(row[-1] == "E11_1" for row in routes):
            parser.error("Expected the World 5 ghost house secret and its cannon")
        choices["E11_1"] = "E11_1_warp"
    if args.world6_side:
        if not any(row[-1] == "F07_1" for row in routes):
            parser.error("The World 6 side route needs 6-A")
        choices.setdefault("F07_1", "F07_1_coins3")
        choices.setdefault("F02_1", "F02_1_shortcut")
    ledger = args.out / "completed.jsonl"
    save = None
    if args.resume:
        done = [json.loads(line) for line in ledger.read_text(encoding="ascii").splitlines()]
        if not done or len(done) > len(routes):
            parser.error("Expected a nonempty prefix of this itinerary")
        for row, recorded in zip(routes, done):
            area = row[-1]
            route = choices.get(area, area)
            if recorded["course"] != area or recorded.get("route", area) != route:
                parser.error(f"Different route at {area}")
            previous = args.out / area
            with tempfile.TemporaryDirectory(dir=args.out) as scratch:
                trace = story["expand_route"](TOOLS/"routes"/(route + ".txt"), Path(scratch), 4)
                if trace.read_text().splitlines() != (previous/"inputs.txt").read_text().splitlines():
                    parser.error(f"Changed controller input at {area}")
            save = previous / "guest.sav"
            snap = (previous / "snapshot.bin").read_bytes()
            chip = guest_copy(snap)
            if (chip != save.read_bytes() or recorded["cell"] != (row[0]-1)*25+row[1]
                    or recorded["earned"] != snap[2312+recorded["cell"]]
                    or recorded["story_sha256"] != hashlib.sha256(story["story_block"](chip)).hexdigest()):
                parser.error(f"Changed story at {area}")
        print("Reusing", len(done), "previous local replays", flush=True)
        routes = routes[len(done):]
    else:
        args.out.mkdir(parents=True, exist_ok=False)
    with ledger.open("a" if args.resume else "x", encoding="ascii") as log:
        for world, node, group, flat, _, area in routes:
            cell = (world - 1) * 25 + node
            route = choices.get(area, area)
            secret = route.endswith("_secret")
            coins = sum(1 << (int(x) - 1) for x in route.removesuffix("_secret").partition("_coins")[2])
            out = args.out / area
            if route in ("B10_1_warp", "E11_1_warp"):
                # Check the flight and restart separately. A world unlock earns no course bit.
                with (args.out / (area + ".log")).open("xb") as output:
                    subprocess.run([sys.executable, "-I", TOOLS/"check_campaign_warp.py",
                                    args.image, save, out] + (["--world5"] if world == 5 else []), stdout=output, stderr=subprocess.STDOUT,
                                   check=True, creationflags=story["FLAGS"], timeout=3900)
                for name in ("inputs.txt", "snapshot.bin", "run.txt"):
                    shutil.copyfile(out/"warp"/name, out/name)
                save = out/"guest.sav"
                proof = json.loads((out/"warp.json").read_text())
                print(json.dumps(dict(course=area, cell=cell, route=route, areas=[flat], earned=0,
                                      story_sha256=proof["story_sha256"])), file=log, flush=True)
                print(area, "cannon to World", proof["world_opened"], "no exit credited", flush=True)
                continue
            if save is None and route == "A01_1":
                cmd = [TOOLS/"check_newer_first.py", args.image, out]
            else:
                if save is None:
                    save = args.out / "blank.sav"
                    save.write_bytes(b"\xff" * 8192)
                expanded = args.out / (area + "-pads")
                expanded.mkdir()
                trace = story["expand_route"](TOOLS/"routes"/(route + ".txt"), expanded, 4)
                cmd = [TOOLS/"search_course.py", args.image, save, trace, out,
                       "--secret" if secret else "--normal", str(cell), "--coins", str(coins)]
            with (args.out/(area + ".log")).open("xb") as output:
                subprocess.run([sys.executable, "-I", *cmd], stdout=output, stderr=subprocess.STDOUT,
                               env=dict(os.environ, VD_MUTE="1", VD_NO_USB="1", SDL_AUDIODRIVER="dummy"),
                               creationflags=story["FLAGS"], timeout=1900, check=True)
            levels = []
            ghost_events = set()
            lower_pipe = pumpkin_switch = high_hill = lowered_hill = False
            lower_room = timed_wall = cave_return = False
            middle_door = left_lift = left_door = team_flag = False
            submerged_gate = castle_team = castle_end = False
            tower_switches = tower_wall = tower_warp = tower_boss = False
            spring_clear = crossed_under = red_switch = False
            lower_switch = wall_open = passed_wall = False
            first_cannon = bridge = last_cannon = False
            bent_pipe = first_gate = timed_floor = both_pipes = False
            cart_rooms = set()
            jumpers = 0
            enemy_started = bounced = False
            for line in (out/"run.txt").read_text(errors="replace").splitlines():
                if not line.startswith("step ") or " {" not in line:
                    continue
                state = json.loads(line[line.index("{"):])
                if state["kind"] != 3:
                    continue
                if not state.get("newer") or [state["world"], state["level"]] != [world-1, node]:
                    raise RuntimeError("Unexpected campaign or map position")
                if not levels or levels[-1] != state["course"][3]:
                    levels.append(state["course"][3])
                if area == "B04_1" and state["riders"] == 15:
                    cart_rooms.add(levels[-1])
                    # The outside seats span 30 px even while riding upside down.
                    # Different power states can add a small perpendicular offset.
                    first, last = state["players"][0], state["players"][3]
                    span2 = sum((first[k] - last[k]) ** 2 for k in ("x", "y"))
                    if not (29*4096)**2 <= span2 <= (32*4096)**2:
                        raise RuntimeError("2-4 lost the minecart seat spacing at " + line.split()[1])
                    if state["jumps"]:
                        jumpers |= state["last_jump"]
                    enemy_started |= bool(state["enemy_starts"])
                    bounced |= state["cart_stomps"] > 0
                if route == "B03_1" and levels[-1] == 27:
                    active = [(p["x"] // 4096, -p["y"] // 4096)
                              for p in state["players"] if p["plays"]]
                    first_cannon |= any(2528 <= x <= 2656 and y <= 928 for x, y in active)
                    bridge |= (first_cannon and int(state["event_flags"], 16) & 0x06000000 == 0x06000000
                               and any(x > 2820 for x, y in active))
                    last_cannon |= bridge and any(x >= 3488 and y <= 880 for x, y in active)
                if area == "B02_1":
                    flags = int(state["event_flags"], 16)
                    playing = [p for p in state["players"] if p["plays"]]
                    lower_switch |= bool(flags & (1 << 24)) and any(-p["y"] > 1024*4096 for p in playing)
                    wall_open |= lower_switch and flags & 0x1800 == 0x1800
                    passed_wall |= wall_open and any(p["x"] > 4784*4096 and -p["y"] < 600*4096 for p in playing)
                if route == "E08_1":
                    ghost_events.add((levels[-1], int(state["event_flags"], 16)))
                if route in ("D10_1", "D10_1_shortcut"):
                    flags = int(state["event_flags"], 16)
                    submerged_gate |= levels[-1] == 181 and flags & 0xffff == 0xffff
                    if levels[-1] == 86:
                        castle_team |= sum(p["plays"] for p in state["players"]) == 4
                        castle_end |= castle_team and bool(flags & 0x200000)
                if route == "D06_1":
                    active = [(p["x"] // 4096, -p["y"] // 4096) for p in state["players"] if p["plays"]]
                    flags = int(state["event_flags"], 16)
                    lower_pipe |= any(x < 500 and 900 <= y <= 1016 for x, y in active)
                    pumpkin_switch |= lower_pipe and bool(flags & 0x10)
                    high_hill |= pumpkin_switch and bool(flags & 0x800) and any(x > 2700 for x, y in active)
                    lowered_hill |= high_hill and not flags & 0x800 and any(x > 2900 for x, y in active)
                if route == "D05_1":
                    if levels[-1] == 74:
                        lower_room |= any(p["plays"] and -p["y"] // 4096 >= 1344 for p in state["players"])
                        timed_wall |= lower_room and (int(state["event_flags"], 16) & 31) == 31
                    if levels[-1] == 73 and timed_wall:
                        cave_return |= sum(p["plays"] for p in state["players"]) == 4
                if route == "D08_1":
                    active = [(p["slot"], p["x"] // 4096, -p["y"] // 4096)
                              for p in state["players"] if p["plays"]]
                    if levels[-1] == 81:
                        middle_door |= len(active) == 4 and all((x, y) == (432, 448) for _, x, y in active)
                        left_lift |= middle_door and any(i == 3 and 368 <= x <= 432 and 1580 <= y <= 1630
                                                       for i, x, y in active)
                        left_door |= left_lift and any(1040 <= x <= 1072 and y == 3568 for _, x, y in active)
                    if levels[-1] == 82:
                        team_flag |= left_door and len(active) == 4 and all(x >= 1504 for _, x, _ in active)
                if route == "D04_1" and levels[-1] == 71:
                    active = [(p["x"] // 4096, -p["y"] // 4096)
                              for p in state["players"] if p["plays"]]
                    spring_clear |= any(2200 <= x <= 2310 and y <= 635 for x, y in active)
                    crossed_under |= spring_clear and any(4240 <= x <= 4300 and y == 688 for x, y in active)
                    red_switch |= crossed_under and (int(state["event_flags"], 16) & 0x3000) == 0x3000
                if route == "D09_1":
                    flags = int(state["event_flags"], 16)
                    if levels[-1] == 83:
                        tower_switches |= flags & 0x1cff == 0x1cff
                        tower_wall |= tower_switches and flags & (0x3fff << 39) == 0x3fff << 39
                        tower_warp |= tower_wall and bool(flags & (1 << 22)) and any(
                            p["plays"] and p["x"] // 4096 >= 1024 for p in state["players"])
                    if levels[-1] == 84:
                        tower_boss |= tower_warp and sum(p["plays"] for p in state["players"]) == 4
                if route == "D03_1" and levels[-1] == 70:
                    flags = int(state["event_flags"], 16)
                    active = [(p["x"] // 4096, -p["y"] // 4096, p["animation"])
                              for p in state["players"] if p["plays"]]
                    bent_pipe |= any(x == 1664 and 460 <= y <= 590 and anim == 93 for x, y, anim in active)
                    first_gate |= bent_pipe and bool(flags & 0x10) and any(x > 2820 and y < 750 for x, y, _ in active)
                    timed_floor |= first_gate and flags & 0x1e0 == 0x1e0 and any(
                        x < 2550 and 2000 <= y <= 2040 for x, y, _ in active)
                    both_pipes |= timed_floor and flags & 0xc600 == 0xc600 and any(
                        x >= 3576 and y > 2070 for x, y, _ in active)
            if route == "E08_1":
                check_ghost_exit(levels, ghost_events)
            check_four_castle(route, levels, submerged_gate, castle_end)
            if route == "D06_1" and (levels != [76] or not lowered_hill):
                raise RuntimeError("4-6 missed the lower pipe, first switch or moving hill")
            if route == "D05_1" and (levels != [73, 74, 73] or not cave_return):
                raise RuntimeError("4-5 missed lower room, timed barrier or four-seat return to the surface")
            if route == "D08_1" and (levels != [80, 81, 82] or not team_flag):
                raise RuntimeError(f"4-Ghost House missing route evidence: {middle_door=} {left_lift=} {left_door=} {team_flag=}")
            if route == "D04_1" and (levels != [71] or not red_switch):
                raise RuntimeError("4-4 missed the spring, platform under the wall or final switch")
            if route == "D09_1" and (levels != [83, 84] or not tower_boss):
                raise RuntimeError("4-Tower missed a switch bank, timed wall, lift transfer or four-seat boss entry")
            if route == "D03_1" and (levels != [69, 70, 69] or not both_pipes):
                raise RuntimeError("4-3 missing cave travel, bent pipe, timed floor or paired pipe switches")
            if area == "B02_1" and not passed_wall:
                raise RuntimeError("2-2 missing lower switch, wall events or return through the pipe wall")
            if route == "B03_1" and (levels != [26, 27, 26, 27, 26] or not last_cannon):
                raise RuntimeError("2-3 missing a room transition, cannon ascent or switch bridge")
            if area == "B04_1" and (cart_rooms != {28, 29} or jumpers != 15 or not enemy_started or not bounced):
                raise RuntimeError("2-4 missing a four-seat ride, jump owner, enemy cart or rebound")
            snap = (out/"snapshot.bin").read_bytes()
            required = (16 if secret else 8) | coins
            if route in ("D04_1", "D07_1"):
                required |= 1  # This route also earns the first Star Coin.
            if not levels or levels[0] != flat or (snap[2312+cell] & required) != required:
                raise RuntimeError("Missing natural entry or session exit")
            save = out/"guest.sav"
            chip = guest_copy(snap)
            save.write_bytes(chip)
            evidence = dict(course=area, cell=cell, areas=levels, earned=snap[2312+cell],
                            story_sha256=hashlib.sha256(story["story_block"](chip)).hexdigest())
            if route != area:
                evidence["route"] = route
            print(json.dumps(evidence), file=log, flush=True)
            print(route, "local exit", hex(snap[2312+cell]), levels, flush=True)


if __name__ == "__main__":
    main()
