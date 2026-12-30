"""Verify the linked collectible reports beginning in World 1 against the checked-in pads.

Checks existing evidence without starting the game. This is a sequence of local
guest handoffs and separate UDP runs, not one uninterrupted online session.
"""
import hashlib
import json
from pathlib import Path
import runpy
import tempfile

ROOT = Path(__file__).resolve().parents[1]
DOCS = ROOT / "docs"
expand = runpy.run_path(str(ROOT / "tools/check_coop_story.py"))["expand_route"]


def reports(name):
    return [json.loads(line) for line in (DOCS / f"NEWER_{name}.jsonl").read_text().splitlines()]


def verify(records, world2=0):
    if not 0 <= world2 <= 5 or len(records) != 8 + world2:
        raise ValueError("Expected eight World 1 courses and the requested World 2 continuation")
    previous = None
    ticks = 0
    with tempfile.TemporaryDirectory() as folder:
        courses = [(f"A{group:02}_1", node, group in (7, 4, 6, 8))
                   for group, node in zip((1, 2, 3, 7, 4, 5, 6, 8), (1, 2, 3, 4, 5, 6, 12, 7))]
        courses += [(f"B{group:02}_1", 26+index, True)
                    for index, group in enumerate((1, 2, 3, 4, 8)[:world2])]
        for record, (course, node, handoff) in zip(records, courses, strict=True):
            route = course + "_coins123"
            if (record["course"] != course or record["route"] != route or record["cell"] != node
                    or record["earned"] != 15 or set(record["peers"]) != {"host", "guest", "guest2", "guest3"}):
                raise ValueError(f"{course} lacks four peers, all three coins or its normal exit")
            if record.get("local_guest") != (previous if handoff else None):
                raise ValueError(f"{course} started from a different guest story")
            source = ROOT / "tools/routes" / (route + ".txt")
            data = expand(source, Path(folder), 4).read_bytes().replace(b"\r\n", b"\n")
            if hashlib.sha256(data).hexdigest() != record["input_sha256"]:
                raise ValueError(f"{course} controls differ from the verified input")
            ticks += data.count(b"\n")
            previous = {"course": course, "story_sha256": record["story_sha256"]}
    return ticks


def main():
    chain = (reports("CHAIN_COINS")[:3] + reports("A07_COINS_NETWORK")
             + reports("A04_A05_TOWER_COINS_NETWORK") + reports("A06_COINS_NETWORK")
             + reports("A08_COINS_NETWORK"))
    for n in (1, 2, 3, 4, 8):
        chain += reports(f"B{n:02}_COINS_NETWORK")
    ticks = verify(chain, world2=5)
    print(f"Through 2-Tower, reports match 13 normal exits, 39 Star Coins and {ticks} four-pad ticks. No new gameplay.")


if __name__ == "__main__":
    main()
