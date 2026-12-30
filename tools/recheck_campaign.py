"""Replay one historical normal route per course locally on a specified native build.

Use private chain directories containing completed.jsonl. Each course starts
from the preceding guest save, never an area override. This is a regression
check, not a connected playthrough or a repeat of the network tests.
"""
import argparse
import hashlib
import json
import os
from pathlib import Path
import runpy
import subprocess
import sys

TOOLS = Path(__file__).resolve().parent
chain = runpy.run_path(str(TOOLS / "check_campaign_chain.py"))
story = chain["story"]


def digest(chip):
    return hashlib.sha256(story["story_block"](chip)).hexdigest()


def candidates(ledgers):
    seeds = {}
    found = {}
    for ledger in sorted(ledgers, key=lambda p: p.stat().st_mtime_ns):
        prev = None
        for line in ledger.read_text().splitlines():
            row = json.loads(line)
            name = row["course"]
            seed = ledger.parent / name / "guest.sav"
            if seed.is_file():
                seeds[name, row["story_sha256"]] = seed
            if row["earned"] & 8 and (prev or name == "A01_1"):
                found[name] = (row, prev)
            prev = (seed, row["story_sha256"])
    # A later retest supersedes the first recording. Prefer the latest
    # matching chain seed over old reports for alternative routes.
    docs = TOOLS.parent / "docs"
    for report in sorted(docs.glob("NEWER_???_NETWORK.jsonl")) + sorted(docs.glob("NEWER_???_RETEST_NETWORK.jsonl")):
        for line in report.read_text().splitlines():
            row = json.loads(line)
            prev = row.get("local_guest")
            if row["course"] in found and "_RETEST_" not in report.name:
                continue
            if prev and row["earned"] & 8:
                seed = seeds.get((prev["course"], prev["story_sha256"]))
                if seed:
                    found[row["course"]] = (row, (seed, prev["story_sha256"]))
    return found


def check(args, row, prev):
    course = row["course"]
    route = row.get("route", course)
    pads = args.out / (course + "-pads")
    pads.mkdir()
    if prev:
        save, expected = prev
        if digest(save.read_bytes()) != expected:
            raise ValueError("Guest story differs from ledger")
    else:
        save = pads / "blank.sav"
        save.write_bytes(b"\xff" * 8192)
    trace = story["expand_route"](TOOLS / "routes" / (route + ".txt"), pads, 4)
    dest = args.out / course
    cmd = [sys.executable, "-I", TOOLS / "search_course.py", args.image, save, trace, dest,
           "--normal", str(row["cell"]), "--core", args.core]
    with (pads / "run.log").open("xb") as log:
        proc = subprocess.run(cmd, stdout=log, stderr=subprocess.STDOUT, timeout=1900,
                              creationflags=story["FLAGS"],
                              env=dict(os.environ, VD_NO_USB="1", VD_MUTE="1", SDL_AUDIODRIVER="dummy"))
    if proc.returncode:
        return {"status": "failed", "code": proc.returncode}
    snap = (dest / "snapshot.bin").read_bytes()
    earned = snap[2312 + row["cell"]]
    if not earned & 8:
        raise ValueError("Missing exit in snapshot")
    actual = digest(chain["guest_copy"](snap))
    return {"status": "same" if actual == row["story_sha256"] else "changed",
            "earned": earned, "story_sha256": actual}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    for key in ("core", "image", "out"):
        parser.add_argument(key, type=Path)
    parser.add_argument("ledgers", type=Path, nargs="+")
    parser.add_argument("--only", action="append", default=[], help="Repeat for specific courses, e.g. H06_1")
    args = parser.parse_args()
    rows = candidates(args.ledgers)
    if args.only:
        missing = set(args.only) - rows.keys()
        if missing:
            parser.error(f"No recorded exit for {sorted(missing)}")
        rows = {c: rows[c] for c in args.only}
    if not rows or not args.core.is_file() or not args.image.is_file():
        parser.error("Need native executable, mounted image and recorded exits")
    args.out.mkdir()
    build = hashlib.sha256(args.core.read_bytes()).hexdigest()
    passed = True
    with (args.out / "audit.jsonl").open("x") as log:
        for course, (row, prev) in sorted(rows.items(), reverse=True):
            try:
                result = check(args, row, prev)
            except (ValueError, OSError, subprocess.SubprocessError, RuntimeError) as e:
                result = {"status": "error", "detail": str(e)}
            print(json.dumps(dict(course=course, route=row.get("route", course),
                                  core_sha256=build, **result)), file=log, flush=True)
            print(course, result["status"], flush=True)
            passed &= result["status"] == "same"
    if not passed:
        raise SystemExit("Some recordings failed or produced a different story. See audit.jsonl.")


if __name__ == "__main__":
    main()
