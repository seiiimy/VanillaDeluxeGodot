"""Enter World 2 castle from the 2-6 shortcut guest save and launch each seat alone.

The first cannon must carry the shared view far enough up the shaft for
the exit to activate and bring all four players to the next room.
"""
import argparse
from pathlib import Path
import runpy
import tempfile

TOOLS = Path(__file__).resolve().parent
compare = runpy.run_path(str(TOOLS / "compare_routes.py"))["compare"]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("mounted", type=Path)
    parser.add_argument("story", type=Path, help="guest.sav after B06_1_shortcut")
    parser.add_argument("--core", type=Path, default=TOOLS.parent / "core/build/coop_test.exe")
    args = parser.parse_args()
    # From node 9, move right, enter the castle and walk up to the pipe.
    prefix = [[mask] * 4 for frames, mask in ((380, 16), (50, 0), (20, 1), (300, 0), (140, 2064))
              for _ in range(frames)]
    choices = []
    for seat, jump in enumerate((10, 19, 20, 20)):
        # Initial positions differ by seat. Only this controller jumps and enters.
        right_jump, down = [0] * 4, [0] * 4
        right_jump[seat], down[seat] = 2065, 128
        choices.append([right_jump] * jump + [down] * 485)
    with tempfile.TemporaryDirectory(prefix="cannon-") as tmp:
        trials = compare(args.core.resolve(), args.mounted.resolve(), args.story.resolve(),
                         prefix, choices, Path(tmp) / "tests", interval=10)
        for seat, rows in enumerate(trials):
            launchers = {p["slot"] for _, state in rows if state.get("course") == [1, 8, 0, 40]
                         for p in state["players"] if p["plays"] and p["animation"] == 61
                         and -p["y"] < 2050 * 4096}
            end = rows[-1][1]
            if (launchers != {seat} or not end.get("newer") or end.get("course") != [1, 8, 0, 41]
                    or sorted(p["slot"] for p in end["players"] if p["plays"]) != [0, 1, 2, 3]):
                raise RuntimeError(f"Seat {seat} failed: launchers {launchers}, final area {end.get('course')}")
            print(f"Seat {seat} launched and all four arrived in B09_2")


if __name__ == "__main__":
    main()
