"""Exercise the final rescue room directly. This is not a campaign clear."""
import argparse
import json
import os
from pathlib import Path
import runpy
import subprocess
import tempfile


TOOLS = Path(__file__).resolve().parent


def verify(log):
    frames = [json.loads(line[line.index("{"):]) for line in log.splitlines()
              if line.startswith("step ") and " {" in line]
    room = [f for f in frames if f.get("course") == [9, 4, 0, 184] and f.get("newer")]
    if not room or any(f["together"] != 4 for f in room):
        raise RuntimeError("Failed to load the four-seat rescue room")
    switch = next((f["frame"] for f in room if int(f["event_flags"], 16) & 1), None)
    if not switch or not 930 <= switch <= 965:
        raise RuntimeError(f"Unexpected switch timing {switch}")
    if len({f["time"] for f in room if 810 <= f["frame"] <= 1700}) != 1:
        raise RuntimeError("The timer ran during the rescue")
    lineup = [f for f in room if 1390 <= f["frame"] <= 1680]
    if len(lineup) < 9:
        raise RuntimeError("The rescue ended before the closing shot")
    for f in lineup:
        positions = sorted((p["x"] // 4096, -p["y"] // 4096) for p in f["players"] if p["plays"])
        if positions != [(624, 2784), (642, 2784), (660, 2784), (678, 2784)]:
            raise RuntimeError(f"Players failed to settle on the floor at {f['frame']}: {positions}")
    if frames[-1]["kind"] != 9 or log.splitlines().count("earned world 0 node 1 mask 08") != 1:
        raise RuntimeError("The isolated room did not return a normal exit to the test map")
    if ", 0 bad rollbacks" not in log:
        raise RuntimeError("Rollback check missing or failed")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("image", type=Path)
    parser.add_argument("--core", type=Path, default=TOOLS.parent / "core/build/coop_test.exe")
    args = parser.parse_args()
    rows = [[0]*4 for _ in range(2002)]
    # Pick the blank file and start the course. Then approach the block,
    # jump and pound it with all four pads on the same tick.
    for start, end, keys in ((311, 320, [16, 0, 0, 0]), (426, 436, [1, 0, 0, 0]),
                             (620, 882, [2064]*4), (882, 902, [2065]*4), (902, 962, [128]*4)):
        rows[start:end] = [keys]*(end-start)
    with tempfile.TemporaryDirectory() as temp:
        work = Path(temp)
        runpy.run_path(str(TOOLS / "search_course.py"))["write_inputs"](rows, work)
        command = [args.core.resolve(), args.image.resolve(), "--mode", "campaign", "--start", "map",
                   "--players", "4", "--story", "--level", "9", "4", "0", "--entrance", "1",
                   "--steps", str(len(rows)), "--log", "30", "--rollback", "2"]
        for i in range(4):
            command.extend(["--p", work / f"p{i}.txt"])
        result = subprocess.run(command, cwd=work, check=True, timeout=1200, text=True,
                                stdout=subprocess.PIPE, creationflags=0x08004000 if os.name == "nt" else 0,
                                env=dict(os.environ, APPDATA=temp, LOCALAPPDATA=temp, VD_MUTE="1",
                                         VD_NO_USB="1", SDL_AUDIODRIVER="dummy"))
        verify(result.stdout)
    print("Four-seat rescue room passed with two-step rollback. Direct room test only.")


if __name__ == "__main__":
    main()
