"""Run four seats from a blank profile through the 1-1 bonus-room triple block."""
import argparse
import json
import os
from pathlib import Path
import runpy
import subprocess
import sys
import tempfile


TOOLS = Path(__file__).resolve().parent


def make_replay(work):
    expand = runpy.run_path(str(TOOLS / "check_coop_story.py"))["expand_route"]
    source = expand(TOOLS / "routes/A01_1_coins12.txt", work, 4)
    rows = [list(map(int, row.split())) for row in source.read_text().splitlines()[:4610]]
    if len(rows) != 4610:
        raise ValueError("The 1-1 route is too short for the pipe approach")
    # Brake on the green pipe and hold down until the room changes.
    for tick in range(3476, 3670):
        rows[tick][3] = 1 if tick < 3485 else 128 if tick < 3596 else 2064
    # All four seats approach the same block. The first jump moves next to it,
    # then each round of simultaneous jumps must trigger only one payout.
    for tick in range(3670, 4610):
        pad = 0
        if tick < 3696:
            pad = 2064
        elif 3740 <= tick < 3757:
            pad = 2065
        elif 3757 <= tick < 3920:
            pad = 1 if tick >= 3780 and (tick - 3780) % 40 < 26 else 65
        elif 3940 <= tick < 3940 + 13 * 42 and (tick - 3940) % 42 < 26:
            pad = 1
        rows[tick] = [pad] * 4
    trace = work / "triple-inputs.txt"
    trace.write_text("".join(" ".join(map(str, row)) + "\n" for row in rows), encoding="ascii")
    return trace


def verify(log):
    frames = [json.loads(line[line.index("{"):]) for line in log.splitlines()
              if line.startswith("step ") and " {" in line]
    stage = [f for f in frames if f["kind"] == 3 and f.get("newer")]
    surface = [f for f in stage if f["course"] == [0, 0, 0, 0]]
    room = [f for f in stage if f["course"] == [0, 0, 0, 2] and f["frame"] >= 3691]
    if not surface or [f["frame"] for f in room] != list(range(3691, 4610, 15)):
        raise RuntimeError("Did not enter and remain in the 1-1 bonus room")
    if any(f["triple_hits"] for f in surface) or surface[-1]["triple_blocks"] != 1:
        raise RuntimeError("The surface block was missing, duplicated or falsely hit")
    previous = 0
    payouts = set()
    start = room[0]
    for f in room:
        if f["triple_blocks"] != 1 or sorted(p["slot"] for p in f["players"]) != [0, 1, 2, 3]:
            raise RuntimeError("Expected a single block and four players")
        hits = f["triple_hits"]
        if hits < previous or hits > previous + 1:
            raise RuntimeError("Expected individual hits to advance the counter")
        previous = hits
        if hits and f["frame"] < 3940:
            raise RuntimeError("The block activated before contact")
        coins = f["coins"] - start["coins"]
        score = f["score"] - start["score"]
        if coins > hits * 3 or score > hits * 300:
            raise RuntimeError("Overlapping players triggered duplicate rewards")
        if coins == hits * 3 and score == hits * 300:
            payouts.add(hits)
        if f["frame"] >= 4246 and (hits, coins, score) != (6, 18, 1800):
            raise RuntimeError("Incorrect final payout or the spent block paid again")
    if payouts != set(range(7)):
        raise RuntimeError(f"Unexpected block payout sequence {sorted(payouts)}")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("image", type=Path)
    parser.add_argument("--core", type=Path, default=TOOLS.parent / "core/build/coop_test.exe")
    args = parser.parse_args()
    with tempfile.TemporaryDirectory() as temp:
        work = Path(temp)
        save = work / "blank.sav"
        save.write_bytes(b"\xff" * 8192)
        trace = make_replay(work)
        output = work / "replay"
        subprocess.run([sys.executable, "-I", "-B", TOOLS / "search_course.py", args.image,
                        save, trace, output, "--core", args.core], check=True, timeout=1800,
                       stdout=subprocess.DEVNULL, creationflags=0x08004000 if os.name == "nt" else 0)
        verify((output / "run.txt").read_text(errors="replace"))
    print("1-1 four-seat triple block passed. Six hits, 18 coins, 1800 points, no further payout.")


if __name__ == "__main__":
    main()
