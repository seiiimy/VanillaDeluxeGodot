"""Repair missed map-to-exit recordings with a single low-priority native worker.

Search is speculative. A candidate only counts after a second controller-only
run from the same save. Nothing is added to the public UDP ledger here.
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
audit = runpy.run_path(str(TOOLS / "recheck_campaign.py"))


def first_play(path, cell):
    with path.open(errors="replace") as f:
        for line in f:
            if not line.startswith("step ") or " {" not in line:
                continue
            _, tick, data = line.split(" ", 2)
            frame = json.loads(data)
            if (frame["kind"] == 3 and frame.get("newer")
                    and frame["world"] * 25 + frame["level"] == cell
                    and len(frame["players"]) == 4):
                return int(tick)
    raise ValueError("No matching four-player entrance")


def run(args, job, seed, pads, cell, start, steps):
    def attempt(name, source, flags):
        with (job / (name + ".log")).open("xb") as f:
            return subprocess.run(
                [sys.executable, "-I", TOOLS / "search_course.py", args.image,
                 seed, source, job / name, "--core", args.core, *flags],
                stdout=f, stderr=subprocess.STDOUT, timeout=1900,
                creationflags=audit["story"]["FLAGS"],
                env=dict(os.environ, VD_NO_USB="1", VD_MUTE="1", SDL_AUDIODRIVER="dummy")
            ).returncode
    if attempt("search", pads, ["--adaptive", "--start", str(start), "--steps", str(steps)]):
        return {"status": "search_error"}
    trial = job / "search"
    if not (trial / "snapshot.bin").exists() or not (trial / "snapshot.bin").read_bytes()[2312 + cell] & 8:
        return {"status": "miss"}
    if attempt("proof", trial / "inputs.txt", ["--normal", str(cell)]):
        return {"status": "replay_failed"}
    proof = job / "proof"
    snap = (proof / "snapshot.bin").read_bytes()
    chip = audit["chain"]["guest_copy"](snap)
    (proof / "guest.sav").write_bytes(chip)
    return {"status": "local_clear", "cell": cell, "earned": snap[2312 + cell],
            "story_sha256": audit["digest"](chip),
            "input_sha256": hashlib.sha256((proof / "inputs.txt").read_bytes()).hexdigest()}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    for key in ("core", "image", "audit", "out"):
        parser.add_argument(key, type=Path)
    parser.add_argument("--skip", action="append", default=[])
    parser.add_argument("ledgers", type=Path, nargs="+")
    args = parser.parse_args()
    rows = audit["candidates"](args.ledgers)
    build = hashlib.sha256(args.core.read_bytes()).hexdigest()
    records = [json.loads(line) for line in (args.audit / "audit.jsonl").read_text().splitlines()]
    if any(r["core_sha256"] != build for r in records):
        parser.error("Use the original audit executable")
    args.out.mkdir(exist_ok=True)
    report = args.out / "results.jsonl"
    done = set(args.skip)
    if report.exists():
        for line in report.read_text().splitlines():
            item = json.loads(line)
            if item["core_sha256"] != build:
                parser.error("Choose a new output folder for a different build")
            done.add(item["course"])
    for record in sorted(records, key=lambda r: r["course"]):
        course = record["course"]
        if course in done or record["status"] != "failed":
            continue
        row, previous = rows[course]
        cell = row["cell"]
        source = args.audit / course
        job = args.out / course
        try:
            seed, expected = previous or (args.audit / (course + "-pads") / "blank.sav", None)
            if expected and audit["digest"](seed.read_bytes()) != expected:
                raise ValueError("Changed starting story")
            if row.get("route", course) != record["route"]:
                raise ValueError("Changed starting route")
            start = first_play(source / "run.txt", cell)
            pads = source / "inputs.txt"
            steps = min(16000, len(pads.read_bytes().splitlines()) + 1300)
            job.mkdir()
            result = run(args, job, seed, pads, cell, start, steps)
        except (OSError, ValueError, subprocess.SubprocessError, RuntimeError) as e:
            result = {"status": "error", "reason": str(e)}
        with report.open("a", encoding="ascii") as f:
            print(json.dumps(dict(course=course, core_sha256=build, **result)), file=f)
        print(course, result["status"], flush=True)


if __name__ == "__main__":
    main()
