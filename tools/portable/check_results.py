"""Validate a completed VD104 app report against the independent Windows table."""
import argparse
import json
from pathlib import Path
import time

HERE = Path(__file__).resolve().parent
EXPECTED = [
    "native extension", "cartridge check", "local import", "fresh campaign",
    "simultaneous direction run jump", "release all fingers", "stylus swapped false",
    "stylus swapped true", "no steps on pause", "both screens and texture",
    "audio samples and peak", "movement and jump", "background pause and save",
    "save bytes", "return to menu", "resume from disk", "Luigi on map with Deluxe selected",
]
for slot in (2, 3, 1):
    EXPECTED += [f"start slot {slot}", f"reset only slot {slot}", f"backup slot {slot}"]
EXPECTED += ["refuse truncated save without overwrite", "minigame entry", "minigame menu", "all courses present"]
COUNTS = (9, 10, 10, 11, 11, 12, 11, 12)
OPENING = dict(peak=26493, samples=437503, time=1624416,
               video="d1a7f2e787628ec5013b3977201ed5865185008aafabd4f635ac7b97d0f2ff8f")


def validate(data, platform, arch=None):
    if data.get("status") != "pass" or data.get("failures") != []:
        raise ValueError(f"Test incomplete or failed: {data.get('failures')}")
    if data.get("platform") != platform or (arch and data.get("arch") != arch):
        raise ValueError("Report is from another platform or architecture")
    if data.get("version") != "1.0.4" or not data.get("engine", "").startswith("4.8-stable"):
        raise ValueError("Unexpected game or engine version")
    if data.get("checks") != EXPECTED or data.get("opening") != OPENING:
        raise ValueError("Player tests or 800-frame reference differ")
    refs = json.loads((HERE / "windows-courses.json").read_text(encoding="utf-8"))
    courses = data["courses"]
    order = [(w, i) for w, n in enumerate(COUNTS, 1) for i in range(n)]
    if len(refs) != len(order) or len(courses) != len(order):
        raise ValueError("Wrong number of course results")
    for row, ref, pair in zip(courses, refs, order):
        if ((ref["world"], ref["index"]) != pair or ref["turn"] != 760 or
                row.get("pass") is not True or row.get("state") is not None or
                any(row[k] != ref[k] for k in ("world", "index", "samples", "video"))):
            raise ValueError(f"Mismatch at world {pair[0]}, course index {pair[1]}")
    return f"{platform} {data['arch']} passed {len(EXPECTED)} checks and {len(order)} course openings"


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("platform")
    p.add_argument("report", type=Path)
    p.add_argument("--arch")
    p.add_argument("--wait", type=int, default=0, help="Max seconds for a fresh app run")
    args = p.parse_args()
    deadline = time.monotonic() + args.wait
    while True:
        data = {}
        if args.report.is_file():
            data = json.loads(args.report.read_text(encoding="utf-8-sig"))
            if data.get("status") != "running":
                print(validate(data, args.platform, args.arch))
                return
        if time.monotonic() >= deadline:
            raise SystemExit(f"Missing or incomplete report. Courses finished: {len(data.get('courses', []))}")
        time.sleep(5)


if __name__ == "__main__":
    main()
