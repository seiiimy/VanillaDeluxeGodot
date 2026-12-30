"""Run a new, muted native process per course. This is an entry
and simulation check, never proof of completion, routes or asset parity.
Pass an original ROM or an in-memory image saved by an isolated test.
No game files are modified. Logs and the index go to a new directory.
"""
import argparse
import csv
import hashlib
import json
from pathlib import Path
import subprocess
import struct

# World, save node, subgroup, flat first area, icon, area name. Indexed
# from gWorld*Nodes in world_map_scene.cpp, excluding houses and cannons.
COURSES = [
    (1, 1, 1, 0, 1, "A01_1"),
    (1, 2, 2, 3, 2, "A02_1"),
    (1, 3, 3, 6, 3, "A03_1"),
    (1, 4, 7, 14, 13, "A07_1"),
    (1, 5, 4, 7, 4, "A04_1"),
    (1, 6, 5, 10, 5, "A05_1"),
    (1, 7, 8, 17, 14, "A08_1"),
    (1, 12, 6, 12, 9, "A06_1"),
    (2, 1, 1, 21, 1, "B01_1"),
    (2, 2, 2, 24, 2, "B02_1"),
    (2, 3, 3, 26, 3, "B03_1"),
    (2, 4, 4, 28, 4, "B04_1"),
    (2, 5, 8, 37, 13, "B08_1"),
    (2, 7, 5, 30, 5, "B05_1"),
    (2, 9, 6, 32, 6, "B06_1"),
    (2, 10, 9, 40, 14, "B09_1"),
    (2, 12, 7, 34, 9, "B07_1"),
    (3, 2, 1, 44, 1, "C01_1"),
    (3, 4, 2, 46, 2, "C02_1"),
    (3, 5, 8, 61, 13, "C08_1"),
    (3, 7, 3, 48, 3, "C03_1"),
    (3, 8, 7, 58, 12, "C07_1"),
    (3, 10, 9, 63, 14, "C09_1"),
    (3, 11, 4, 51, 9, "C04_1"),
    (3, 13, 5, 54, 10, "C05_1"),
    (3, 15, 6, 56, 11, "C06_1"),
    (4, 1, 1, 66, 1, "D01_1"),
    (4, 2, 2, 67, 2, "D02_1"),
    (4, 3, 3, 69, 3, "D03_1"),
    (4, 4, 9, 83, 13, "D09_1"),
    (4, 6, 4, 71, 4, "D04_1"),
    (4, 8, 8, 80, 12, "D08_1"),
    (4, 9, 5, 73, 5, "D05_1"),
    (4, 10, 6, 76, 6, "D06_1"),
    (4, 11, 10, 85, 14, "D10_1"),
    (4, 14, 7, 78, 9, "D07_1"),
    (5, 1, 1, 88, 1, "E01_1"),
    (5, 3, 2, 89, 2, "E02_1"),
    (5, 5, 9, 102, 13, "E09_1"),
    (5, 7, 3, 91, 3, "E03_1"),
    (5, 8, 8, 99, 12, "E08_1"),
    (5, 10, 4, 93, 4, "E04_1"),
    (5, 11, 10, 104, 14, "E10_1"),
    (5, 13, 5, 94, 9, "E05_1"),
    (5, 16, 6, 96, 10, "E06_1"),
    (5, 18, 7, 97, 11, "E07_1"),
    (6, 2, 1, 107, 1, "F01_1"),
    (6, 4, 2, 109, 2, "F02_1"),
    (6, 5, 9, 122, 13, "F09_1"),
    (6, 6, 3, 111, 3, "F03_1"),
    (6, 7, 4, 113, 4, "F04_1"),
    (6, 8, 10, 124, 21, "F10_1"),
    (6, 10, 5, 114, 5, "F05_1"),
    (6, 11, 6, 116, 6, "F06_1"),
    (6, 12, 11, 126, 14, "F11_1"),
    (6, 13, 7, 119, 9, "F07_1"),
    (6, 19, 8, 121, 10, "F08_1"),
    (7, 1, 1, 129, 1, "G01_1"),
    (7, 2, 9, 144, 12, "G09_1"),
    (7, 3, 2, 130, 2, "G02_1"),
    (7, 4, 3, 132, 3, "G03_1"),
    (7, 5, 10, 147, 13, "G10_1"),
    (7, 6, 4, 134, 4, "G04_1"),
    (7, 7, 5, 135, 5, "G05_1"),
    (7, 8, 8, 142, 9, "G08_1"),
    (7, 10, 11, 149, 14, "G11_1"),
    (7, 16, 6, 138, 6, "G06_1"),
    (7, 17, 7, 141, 7, "G07_1"),
    (8, 1, 1, 151, 1, "H01_1"),
    (8, 2, 2, 153, 2, "H02_1"),
    (8, 3, 9, 167, 13, "H09_1"),
    (8, 4, 3, 156, 3, "H03_1"),
    (8, 5, 4, 158, 4, "H04_1"),
    (8, 6, 11, 171, 14, "H11_1"),
    (8, 7, 5, 160, 5, "H05_1"),
    (8, 8, 6, 162, 6, "H06_1"),
    (8, 9, 7, 164, 7, "H07_1"),
    (8, 10, 8, 165, 8, "H08_1"),
    (8, 11, 10, 169, 21, "H10_1"),
    (8, 12, 12, 173, 22, "H12_1"),
]


def areas(image, include_all):
    # Use the native file table rather than assuming two files per area.
    table = (Path(__file__).resolve().parents[1] / 'core/game/src/main/course_table.cpp').read_text()
    ids = table.split("gCourseTableFileIds[185] = {", 1)[1].split("}", 1)[0]
    ids = [131 + (int(value.strip(), 0) & 65535) for value in ids.split(",") if value.strip()]
    assert len(ids) == 185
    fat = struct.unpack_from("<I", image, 0x48)[0]
    # The 80 primary courses occupy the first 176 table slots. Some
    # entrances use a one-based offset from the original course to visit
    # a room outside its contiguous block. Keep that course context.
    starts = sorted([row[3] for row in COURSES] + [176])
    mounted = image[0x1ac:0x1b0] == b"VDN2"
    for w, node, group, first, icon, name in COURSES:
        limit = starts[starts.index(first) + 1] if include_all else first + 1
        pending = list(range(first, limit))
        seen = set(pending)
        for flat in pending:
            start, end = struct.unpack_from("<II", image, fat + ids[flat] * 8)
            offset, size = struct.unpack_from("<II", image, start + 40)
            assert offset + size <= end - start and size % 20 == 0
            views, length = struct.unpack_from("<II", image, start + 56)
            valid = image[start+views+8:start+views+length:16]
            entries = [image[start+i:start+i+20] for i in range(offset, offset + size, 20)]
            if include_all and mounted:
                for entry in entries:
                    target = first + entry[9] - 1
                    if entry[9] and target < len(ids) and target not in seen:
                        pending.append(target)
                        seen.add(target)
            doors = [d for d in entries if d[18] in valid]
            # Exits may have ID 0 but no containing view. On subsequent
            # maps prefer a real inbound door instead of an exit-only pipe.
            doors.sort(key=lambda d: (flat > first and not (d[15] & 128), d[8] != 0))
            if entries and not doors:
                raise ValueError(f"{name} area {flat} has no valid entry")
            door = doors[0][8] if doors else None
            yield (w, node, group, flat, icon, name[:-1] + str(flat - first + 1)), door


def check(args, course, pad, door):
    w, node, group, flat, icon, name = course
    index = int(name.rsplit("_", 1)[1]) - 1
    task = [args.core, args.rom, "--mode", "campaign", "--start", "map", "--story", "--players", str(args.players),
            "--no-draw", "--steps", str(args.steps), "--log", "25", "--bot", str((1 << args.players) - 1), "--p", pad,
            "--level", str(w - 1), str(group - 1), str(index), "--entrance", str(door)]
    if args.render:
        task.remove("--no-draw")
        # Raw frames from the native renderer. Keep them local to the
        # test profile, separate from any redistributable report.
        for step in args.render:
            task.extend(["--shot", str(step), str(args.out / f"{name}-{step}.bmp")])
    if args.extras:
        task.extend(["--deluxe", "0"])
    file = args.out / (name + ".txt")
    with file.open("xb") as log:
        try:
            rc = subprocess.run(task, creationflags=0x08004000, stdin=subprocess.DEVNULL,
                                stdout=log, stderr=subprocess.STDOUT, timeout=150).returncode
        except subprocess.TimeoutExpired:
            rc = "timeout"
    if args.render:
        for step in args.render:
            frame = args.out / f"{name}-{step}.bmp"
            if not frame.is_file() or frame.stat().st_size < 54:
                rc = rc or "missing frame"
    frames = []
    for line in file.read_text(errors="replace").splitlines():
        if line.startswith("step ") and " {" in line:
            try:
                state = json.loads(line[line.index("{"):])
            except json.JSONDecodeError:
                # Fatal native diagnostics may interrupt the final buffered line.
                rc = rc or "incomplete native log"
                continue
            if state.get("kind") == 3:
                frames.append(state)
    # A write past the layer allocation can damage the platform clock
    # while leaving all four players present and the course ID correct.
    if any(f["frame"] != f["turn"] for f in frames):
        rc = rc or "frame clock mismatch"
    observed = frames[0].get("course", []) if frames else []
    match = observed == [w - 1, group - 1, index, flat]
    if "[core " in file.read_text(errors="replace") and "null pointer" in file.read_text(errors="replace"):
        rc = rc or "null pointer"
    ticks = [f for f in frames if f.get("course") == observed and len(f["players"]) == args.players and len({int(p["slot"]) for p in f["players"]}) == args.players]
    duration = ticks[-1]["turn"] - ticks[0]["turn"] if ticks else 0
    ok = not rc and match and duration >= 100 and bool(frames[0].get("newer")) == args.mounted
    return [w, node, group, name, flat, str(observed), duration, rc, "pass" if ok else "fail"]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("rom", type=Path)
    parser.add_argument("out", type=Path)
    parser.add_argument("--core", type=Path, default=Path(__file__).resolve().parents[1] / "core/build/coop_test.exe")
    parser.add_argument("--steps", type=int, default=850)
    parser.add_argument("--players", type=int, default=2, choices=(2, 3, 4))
    parser.add_argument("--extras", action="store_true")
    parser.add_argument("--render", type=int, nargs="+", help="Capture both internal buffers before the game UI applies the player layout")
    parser.add_argument("--areas", action="store_true", help="Exercise secondary areas at a declared entrance too")
    parser.add_argument("--only", nargs="+")
    args = parser.parse_args()
    if args.render and not all(0 <= step < args.steps for step in args.render):
        parser.error("Render steps must be in the requested run")
    with args.rom.open("rb") as game:
        args.mounted = game.read(512)[0x1ac:0x1b0] == b"VDN2"
    if args.mounted and args.extras:
        parser.error("Pick one campaign")
    if not args.mounted and hashlib.sha256(args.rom.read_bytes()).hexdigest() != "9f67fef1b4c73e966767f6153431ada3751dc1b0da2c70f386c14a5e3017f354":
        parser.error("Supply the original US file or a validated adapter image")
    assert len(set(r[-1] for r in COURSES)) == 80
    plan = list(areas(args.rom.read_bytes(), args.areas))
    if args.only and set(args.only) - {r[-1] for r, _ in plan}:
        parser.error("Unknown area name (use --areas to include secondary areas)")
    args.out.mkdir(parents=True, exist_ok=False)
    pad = args.out / "menu.txt"
    pad.write_text("@9 310 318 RIGHT\n@9 425 434 A\n@9 535 544 A\n", encoding="ascii")
    count = failed = unused = 0
    with (args.out / "results.csv").open("x", newline="") as out:
        table = csv.writer(out)
        table.writerow(["world", "map_node", "subgroup", "area", "flat_index", "observed", f"{args.players}_player_ticks", "exit_code", "entry_check"])
        for course, door in plan:
            if args.only and course[-1] not in args.only:
                continue
            if door is None:
                w, node, group, flat, icon, name = course
                table.writerow([w, node, group, name, flat, "", 0, "", "no entrance"])
                unused += 1
                continue
            row = check(args, course, pad, door)
            table.writerow(row)
            out.flush()
            count += 1
            failed += row[-1] == "fail"
            if row[-1] == "fail" or count % 10 == 0:
                print(count, row, flush=True)
    print(f"Entry checks {count - failed}/{count}. {unused} without an entrance. Clears and secrets not assessed.")
    return int(failed != 0)


if __name__ == "__main__":
    raise SystemExit(main())
