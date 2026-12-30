"""Reach the normal 1-1 exit from a fresh map with four controllers and write a network trace.
This test uses no course override, forced power, item grant, teleport or goal hook.
"""
import argparse
import json
import os
from pathlib import Path
import re
import subprocess
import runpy

ROOT = Path(__file__).resolve().parents[1]


def main():
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("image", type=Path)
    ap.add_argument("output", type=Path)
    ap.add_argument("--core", type=Path, default=ROOT/"core/build/coop_test.exe")
    ap.add_argument("--render", action="store_true")
    args = ap.parse_args()
    with args.image.open("rb") as f:
        f.seek(0x1ac)
        if f.read(68) != b"VDN285ebd2cefe2eb56ae1b97bbcc562025bff0dcbe4073a4140a92f919b87fe09f6":
            ap.error("Supply the private Newer DS US 1.19 mounted image")
    out = args.output
    out.mkdir(parents=True, exist_ok=False)
    expand = runpy.run_path(str(ROOT/"tools/check_coop_story.py"))["expand_route"]
    write = runpy.run_path(str(ROOT/"tools/search_course.py"))["write_inputs"]
    trace = expand(ROOT/"tools/routes/A01_1.txt", out, 4)
    rows = trace.read_text(encoding="ascii").splitlines()
    write([list(map(int, row.split())) for row in rows], out)
    cmd = [args.core, args.image, "--mode", "campaign", "--story", "--start", "map",
           "--players", "4", "--steps", str(len(rows)), "--log", "15",
           "--pad-out", out/"inputs.txt", "--story-out", out/"snapshot.bin"]
    if args.render:
        for tick in (1510, 2800, 3110, 3300, 3520):
            cmd += ["--shot", str(tick), out/f"{tick}.bmp"]
    else:
        cmd.append("--no-draw")
    for seat in range(4):
        cmd += ["--p", out/f"p{seat}.txt"]
    log = out/"run.txt"
    with log.open("wb") as f:
        subprocess.run(cmd,stdout=f,stderr=subprocess.STDOUT,check=True,timeout=600,
                       creationflags=0x08004000 if os.name=="nt" else 0)
    result = log.read_text(errors="replace")
    frames = [json.loads(s[s.index("{"):]) for s in result.splitlines() if s.startswith("step ") and " {" in s]
    active = [s for s in frames if s["kind"] == 3]
    if not active or active[0].get("course") != [0,0,0,0] or not active[0].get("newer"):
        raise RuntimeError("Did not start the first campaign course")
    if sorted(p["slot"] for p in active[0]["players"]) != [0,1,2,3]:
        raise RuntimeError("Missing a starting seat")
    mask = re.search(r"earned world 0 node 1 mask ([0-9a-fA-F]+)",result)
    if not mask or not int(mask[1],16) & 8 or frames[-1]["kind"] != 9:
        raise RuntimeError("Expected the normal exit and a return to the map")
    # A neutral tail allows peers to finish confirming the map independently.
    inputs = (out/"inputs.txt").read_text().splitlines()
    if inputs != rows or any(len(row.split()) != 4 for row in inputs):
        raise RuntimeError("Incomplete trace")
    (out/"first.txt").write_text("\n".join(inputs)+"\n", encoding="ascii")
    print("A01_1 normal exit, four seats, returned to map, earned mask",mask[1])


if __name__ == "__main__":
    main()
