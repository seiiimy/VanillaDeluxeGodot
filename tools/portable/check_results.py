"""Validate a completed VD104 app report against the independent Windows table."""
import argparse
import json
from pathlib import Path
import time

HERE = Path(__file__).resolve().parent
EXPECTED = [
    "native extension", "cartridge check", "local import", "menu size 2048",
    "menu size 648", "fresh campaign",
    "simultaneous direction run jump", "release all fingers", "stylus at (1152.0, 2048.0)",
    "stylus at (1152.0, 648.0)", "no steps on pause", "both screens and texture",
    "audio samples and peak", "movement and jump", "background pause and save",
    "save bytes", "return to menu", "resume from disk", "Luigi on map with Deluxe selected",
]
for slot in (2, 3, 1):
    EXPECTED += [f"start slot {slot}", f"reset only slot {slot}", f"backup slot {slot}"]
EXPECTED += ["refuse truncated save without overwrite", "minigame entry", "minigame menu",
             "campaign co-op", "two controller inputs", "two independent players",
             "widescreen composition", "local versus", "two distinct match views"]
for count in (2, 3, 4):
    EXPECTED += [f"stylus routing {count}", f"minigame exchange and views {count}"]
EXPECTED += ["linked play preserves campaign", "all courses present"]
COUNTS = (9, 10, 10, 11, 11, 12, 11, 12)
OPENING = dict(peak=26493, samples=437503, time=1624416,
               video="d1a7f2e787628ec5013b3977201ed5865185008aafabd4f635ac7b97d0f2ff8f")

# Frame digests from the deterministic local multiplayer run on Windows.
WIDE = '68f1f675d2906873033769fdafdf27fd31d2c96b9a7c520694af283c6d2bb750'
PARTY = {'2': ['95d987819fc49c72cc10124e384266f1c4142233082b8c3f62bfcfa3c3854b14',
       '86185be4499f74153e1338a0397131268da1439f15a9d767cd6a1151cb0c5239'],
 '3': ['b56dd58490ab2dcd508b27320f61960860150a0e05b051bc68d7bbf5b47f5c21',
       '470af4703aefdd61e9df464fddc140a2df745406cecd2063fe23e523654f179d',
       '017848391e7502dc9c7ba052264b6fcc86a444dcda499b846a47acc1956c7841'],
 '4': ['14005bbf11e49fa9becbf3d2555829bb64259517c81c436365723341ff1c53dd',
       'f53e22ee0ab9818ed426e971c9d381c48071b47dc889553a0d78b76190c6134d',
       '9b1544ae0e327e41627584aff2f32dd98d5dbf2c92cc80c941958113d55d5998',
       '6352f4d89744fd37e1ec55cff2c78e844b1d471d81b81e2d87ce4d27a68e3f94']}


def validate(data, platform, arch=None):
    if data.get("status") != "pass" or data.get("failures") != []:
        raise ValueError(f"Test incomplete or failed: {data.get('failures')}")
    if data.get("platform") != platform or (arch and data.get("arch") != arch):
        raise ValueError("Report is from another platform or architecture")
    if data.get("version") != "1.0.4" or not data.get("engine", "").startswith("4.8-stable"):
        raise ValueError("Unexpected game or engine version")
    if data.get("checks") != EXPECTED or data.get("opening") != OPENING:
        raise ValueError("Player tests or 800-frame reference differ")
    if data.get("party") != PARTY or data.get("wide") != WIDE:
        raise ValueError("Minigame views or widescreen frame differ from the Windows test")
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
