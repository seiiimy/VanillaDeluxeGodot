"""Replay the 4-6 room change from a confirmed 4-5 guest save. No exit credit."""
import argparse
import os
from pathlib import Path
import re
import runpy
import subprocess
import tempfile

TOOLS = Path(__file__).resolve().parent


def verify(log):
    players = re.findall(r"^player (\d+): .*? rect (\d+) .*? water (-?\d+) surface (-?\d+)", log, re.M)
    if len(players) != 4 or {p[0] for p in players} != set("1234"):
        raise RuntimeError("Missing seat diagnostics")
    if any(rect != "1" or int(water) != -1016 * 4096 for _, rect, water, _ in players):
        raise RuntimeError("Wrong room or poison level after the pipe")
    if int(dict((p[0], p[3]) for p in players)["1"]) != -1016 * 4096:
        raise RuntimeError("Stale player contact surface")
    if "end: step 1922 scene 3 " not in log or "0 bad rollbacks" not in log:
        raise RuntimeError("Incomplete native replay")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("image", type=Path)
    parser.add_argument("guest", type=Path)
    args = parser.parse_args()
    with tempfile.TemporaryDirectory() as tmp:
        out = Path(tmp)
        trace = runpy.run_path(str(TOOLS / "check_coop_story.py"))["expand_route"](
            TOOLS / "routes/D06_1_pipe.txt", out, 4)
        rows = runpy.run_path(str(TOOLS / "compare_routes.py"))["read_trace"](trace)
        runpy.run_path(str(TOOLS / "search_course.py"))["write_inputs"](rows, out)
        cmd = [TOOLS.parent / "core/build/coop_test.exe", args.image, "--mode", "campaign",
               "--story", "--save", args.guest, "--start", "map", "--players", "4",
               "--no-draw", "--numbers", "1920", "--steps", str(len(rows))]
        for seat in range(4):
            cmd.extend(["--p", out / f"p{seat}.txt"])
        verify(subprocess.check_output(cmd, timeout=600, text=True,
               env=dict(os.environ, VD_MUTE="1", VD_NO_USB="1", SDL_AUDIODRIVER="dummy"),
               creationflags=0x08004000 if os.name == "nt" else 0))
        print("4-6 room and poison height passed on four slots")


if __name__ == "__main__":
    main()
