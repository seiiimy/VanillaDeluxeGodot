"""Check four native inputs on player-provided Newer DS 1.19 data, without UI or audio."""
import argparse
import json
import os
from pathlib import Path
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]


def run(core, image, work, name, level, pads, extra):
    cmd = [core, image, "--mode", "campaign", "--story", "--start", "map", "--players", "4",
           "--no-draw", "--verbose", "--level", *level, "--steps", "1130", "--log", "2",
           "--rollback", "2", *extra]
    for player, inputs in enumerate(pads):
        path = work / f"{name}-{player}.txt"
        menu = "" if player else "@9 310 318 RIGHT\n@9 425 434 A\n@9 535 544 A\n"
        path.write_text(menu + "".join(f"@3 {row}\n" for row in inputs), encoding="ascii")
        cmd += ["--p", path]
    out = subprocess.run(cmd, capture_output=True, timeout=420, check=True,
                         env=dict(os.environ, VD_MUTE="1", VD_NO_USB="1", SDL_AUDIODRIVER="dummy"),
                         creationflags=0x08004000 if os.name == "nt" else 0)
    result = (out.stdout + out.stderr).decode(errors="replace")
    if ", 0 bad rollbacks" not in result or "null pointer" in result:
        raise RuntimeError(result[-300:])
    states = [json.loads(row[row.index("{"):]) for row in result.splitlines()
              if row.startswith("step ") and " {" in row and '"kind":3,' in row]
    if not states or not all(s.get("newer") and s["course"][:3] == list(map(int, level)) for s in states):
        raise RuntimeError(f"{name} did not enter requested mounted area")
    return states


def main():
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("mounted", type=Path)
    ap.add_argument("--core", type=Path, default=ROOT / "core/build/coop_test.exe")
    args = ap.parse_args()
    with args.mounted.open("rb") as stream:
        stream.seek(0x1ac)
        if stream.read(68) != b"VDN285ebd2cefe2eb56ae1b97bbcc562025bff0dcbe4073a4140a92f919b87fe09f6":
            ap.error("This replay needs the private US 1.19 mounted test image")
    with tempfile.TemporaryDirectory() as directory:
        work = Path(directory)
        jumps = [["151 184 A"], ["153 167 A", "217 238 A"], ["279 310 A"], ["345 368 A"]]
        states = run(args.core, args.mounted, work, "cart", ["7", "9", "1"], jumps, ["--entrance", "0"])
        owners = []
        for s in states:
            if s["riders"] != 15:
                if owners and len(owners) < 9:
                    raise RuntimeError("A rider left during the four jumps")
                continue
            key = (s["cart_owner"], s["jumps"])
            if not owners or owners[-1] != key:
                owners.append(key)
        expected = [(0, 0)]
        for i in range(4):
            expected.extend([(1 << i, i + 1), (0, i + 1)])
        if owners != expected:
            raise RuntimeError(f"wrong jump ownership {owners}")
        print("H10_2 cart controls", owners)
        loops = run(args.core, args.mounted, work, "loops", ["1", "3", "1"], [[], [], [], []], ["--entrance", "0"])
        if not any(s["loops"] == 3 and s["loop_layers"] == 2 for s in loops):
            raise RuntimeError("B04_2 has missing minecart loop layers")
        print("B04_2 loaded all three loops and both texture layers")
        shots = [[f"{86+22*i} {93+22*i} Y", f"{218+22*i} {233+22*i} Y+UP"] for i in range(4)]
        states = run(args.core, args.mounted, work, "hammer", ["0", "0", "0"], shots, ["--power", "5"])
        if states[-1]["throws"] != [2, 2, 2, 2]:
            raise RuntimeError("Hammer input missing on at least one seat")
        print("A01_1 forced Hammer", states[-1]["throws"])
        print("All three 1,130-step runs matched after two-frame replay")


if __name__ == "__main__":
    main()
