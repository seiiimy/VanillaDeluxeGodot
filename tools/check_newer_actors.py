"""Check the native object list for extra player actors on Newer DS 1.19."""
import argparse
import json
import os
from pathlib import Path
import re
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]


def probe(core, image, pads, course, entry, tick, *, shower=False):
    command = [core, image, "--mode", "campaign", "--story", "--start", "map",
               "--players", "4", "--no-draw", "--log", str(tick), "--objects", str(1080 if shower else tick),
               "--steps", str(tick + 1), "--level", *map(str, course[:3]), "--entrance", str(entry)]
    for pad in pads:
        command += ["--p", pad]
    run = subprocess.run(command, capture_output=True, check=True, timeout=120,
                         env=dict(os.environ, VD_MUTE="1", VD_NO_USB="1", SDL_AUDIODRIVER="dummy"),
                         creationflags=0x08004000 if os.name == "nt" else 0)
    result = (run.stdout + run.stderr).decode(errors="replace")
    row = next((s for s in result.splitlines() if s.startswith(f"step {tick} ")), "")
    state = json.loads(row[row.index("{"):]) if "{" in row else {}
    if state.get("course") != course or not state.get("newer"):
        raise RuntimeError(f"Did not reach {course} at step {tick}")
    # The JSON roster only reports registered seats. An extra SlotPlayer can
    # still be colliding and drawing, so count PROCESS_KIND_SLOT_PLAYER (0x15)
    # independently in the execute list.
    actors = re.findall(r"^(\d+) kind 21 param ", result, re.MULTILINE)
    slots = sorted(p["slot"] for p in state["players"])
    if slots != [0, 1, 2, 3] or len(actors) != 4:
        raise RuntimeError(f"{course} step {tick}: slots {slots}, native player actors {actors}")
    if shower:
        # A volcanic shower must actually open the solid floor at y=416.
        # The four pads run back through the opening, then below the ledge.
        if not re.search(r"^\d+ kind 121 param ", result, re.MULTILINE):
            raise RuntimeError("Missing WYougan actor for sprite 2 in 6-3")
        for p in state["players"]:
            if not (p["plays"] and p["x"] >= 640 * 4096 and -p["y"] >= 496 * 4096):
                raise RuntimeError(f"6-3 slot {p['slot']} did not cross under the rock floor")
        print("6-3 volcanic shower opened the floor for all four players")
    print(f"{course} step {tick}: four registered slots and four native player actors")
    return state["players"]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("mounted", type=Path)
    parser.add_argument("--core", type=Path, default=ROOT / "core/build/coop_test.exe")
    args = parser.parse_args()
    with args.mounted.open("rb") as stream:
        stream.seek(0x1ac)
        if stream.read(68) != b"VDN285ebd2cefe2eb56ae1b97bbcc562025bff0dcbe4073a4140a92f919b87fe09f6":
            parser.error("Supply the private Newer DS US 1.19 mounted image")
    with tempfile.TemporaryDirectory() as directory:
        pads = [Path(directory) / f"p{i}.txt" for i in range(4)]
        for i, pad in enumerate(pads):
            menu = "" if i else "@9 310 318 RIGHT\n@9 425 434 A\n@9 535 544 A\n"
            pad.write_text(menu + "@3 100 600 RIGHT+Y\n", encoding="ascii")
        probe(args.core, args.mounted, pads, [0, 0, 0, 0], 0, 810)    # A01_1, sprite 6
        probe(args.core, args.mounted, pads, [1, 0, 1, 22], 12, 910)  # B01_2, sprite 8
        for pad in pads:
            pad.write_text("@9 310 318 RIGHT\n@9 425 434 A\n@9 535 544 A\n"
                           "@3 0 600 RIGHT+Y\n@3 601 680 LEFT+Y\n@3 681 1000 RIGHT+Y\n", encoding="ascii")
        probe(args.core, args.mounted, pads, [5, 2, 1, 112], 0, 1500, shower=True)  # F03_2, sprite 2
        # A 1.19 dash panel accelerates each rider independently. Stagger the
        # pairs so one pair is still approaching the first panel.
        for i, pad in enumerate(pads):
            delay = 105 if i % 2 else 0
            pad.write_text("@9 310 318 RIGHT\n@9 425 434 A\n@9 535 544 A\n"
                           f"@3 {delay} 400 RIGHT+Y\n", encoding="ascii")
        players = probe(args.core, args.mounted, pads, [5, 9, 0, 124], 0, 821)
        for player in players:
            x = player["x"] // 4096
            low, high = (255, 285) if player["slot"] % 2 else (410, 450)
            if not player["plays"] or not low <= x <= high:
                raise RuntimeError(f"F10_1 dash panel slot {player['slot']}, x={x}")
        print("F10_1 dash panel accelerated the leading pair independently")
        # Area 116 enables midair jumps via view byte 12. Trigger different
        # pairs after the initial launch, while all four players are falling.
        for pair in (0, 1):
            for i, pad in enumerate(pads):
                jump = "@3 230 270 A\n" if i % 2 == pair else ""
                pad.write_text("@9 310 318 RIGHT\n@9 425 434 A\n@9 535 544 A\n"
                               "@3 0 400 RIGHT+Y\n" + jump, encoding="ascii")
            players = probe(args.core, args.mounted, pads, [5, 5, 0, 116], 0, 990)
            for player in players:
                height = -player["y"] / 4096
                expected = (677, 691) if player["slot"] % 2 == pair else (765, 779)
                if not player["plays"] or not expected[0] <= height <= expected[1]:
                    raise RuntimeError(f"6-6 midair jump pair {pair}, slot {player['slot']}, y={height}")
        print("6-6 independent midair jumps verified for both pairs of players")


if __name__ == "__main__":
    main()
