"""Check a four-seat Newer DS A08_1 controller replay log from search_course.py.

Use --slot for the zero-based player who hit the skull switch. The replay must
continue to the World 2 map. A normal exit alone can mask an offscreen ending.
"""

import argparse
import json
import re
from pathlib import Path


def check(log: Path, slot: int) -> None:
    result = log.read_text(errors="replace")
    seen = set()
    entered = False
    for line in result.splitlines():
        if not line.startswith("step ") or " {" not in line:
            continue
        frame = json.loads(line[line.index("{"):])
        if not frame.get("newer") or frame.get("course") != [0, 7, 0, 19]:
            continue
        entered |= sorted(p["slot"] for p in frame["players"]) == [0, 1, 2, 3]
        for p in frame["players"]:
            # PLAYER_ANIMATION_BOSS_KEY_GET followed by FIND / FIND_LOOP.
            if not p["plays"] or p["animation"] not in (0x87, 0x84, 0x85):
                continue
            x, y = p["x"] // 4096, -p["y"] // 4096
            # A08_3's view starts at y=304 and ends at 496. Its skull switch
            # is at column 62. The winner walks right along the stone landing.
            if p["slot"] != slot or x < 62 * 16 or not 304 <= y < 496:
                raise ValueError(f"Wrong castle lead or location at frame {frame['frame']}: "
                                 f"slot {p['slot']} at ({x}, {y}), expected slot {slot} on the landing")
            if p["animation"] == 0x87:
                seen.add("key")
            elif "key" in seen:
                seen.add("escort")
    if not entered or seen != {"key", "escort"}:
        raise ValueError("Missing four-seat A08_3 entrance, key or escort")
    earned = re.search(r"earned world 0 node 7 mask ([0-9a-fA-F]+)", result)
    if not earned or not (int(earned[1], 16) & 8):
        raise ValueError("Missing normal castle exit")
    if "confirmed map world 1 node 0," not in result or not re.search(
            r"^end: step \d+ scene 9 .*?, 0 bad rollbacks$", result, re.MULTILINE):
        raise ValueError("Missing verified World 2 map return")
    print(f"A08_3 slot {slot} completed the ending on the landing and reached World 2")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("log", type=Path)
    parser.add_argument("--slot", type=int, default=0, choices=range(4))
    args = parser.parse_args()
    check(args.log, args.slot)
