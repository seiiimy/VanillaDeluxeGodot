"""Play each local campaign replay on four UDP peers. A guest hosts the next course."""
import argparse
import hashlib
import json
from pathlib import Path
import re
import runpy
import subprocess
import sys

TOOLS = Path(__file__).resolve().parent
story = runpy.run_path(str(TOOLS / "check_coop_story.py"))
PEERS = ("host", "guest", "guest2", "guest3")


def main():
    ap = argparse.ArgumentParser(description=__doc__)
    for name in ("editor", "rom", "campaign", "patched", "local", "out"):
        ap.add_argument(name, type=Path)
    ap.add_argument("--delay", default="20 3 0.005")
    ap.add_argument("--reuse-mount", type=Path, metavar="IMAGE",
                    help="Reuse a verified campaign image in isolated replay profiles")
    ap.add_argument("--report", type=Path, help="Write a shareable JSONL record after checking every peer")
    ap.add_argument("--verify-only", action="store_true", help="Require a completed ledger and start no games")
    ap.add_argument("--through", metavar="COURSE",
                    help="Stop after this exact course, even when another local route has since been appended.")
    ap.add_argument("--start-at", metavar="COURSE",
                    help="Start a new run at this course from the preceding verified local guest. "
                         "The report excludes all earlier courses and identifies the local seed.")
    a = ap.parse_args()
    courses = [json.loads(x) for x in (a.local / "completed.jsonl").read_text().splitlines()]
    if not courses or courses[0]["course"] != "A01_1":
        ap.error("Supply a local chain starting from a blank map")
    if a.through:
        names = [row["course"] for row in courses]
        if names.count(a.through) != 1:
            ap.error("End course must occur exactly once in the local chain")
        courses = courses[:names.index(a.through) + 1]
    previous = None
    seed = None
    if a.start_at:
        names = [row["course"] for row in courses]
        if names.count(a.start_at) != 1:
            ap.error("Start course must occur exactly once in the local chain")
        offset = names.index(a.start_at)
        if not offset:
            ap.error("Omit --start-at for the full chain")
        make_guest = runpy.run_path(str(TOOLS / "check_campaign_chain.py"))["guest_copy"]
        for earlier in courses[:offset]:
            path = a.local / earlier["course"]
            previous = path / "guest.sav"
            snapshot = (path / "snapshot.bin").read_bytes()
            chip = make_guest(snapshot)
            cannon = {"B10_1_warp": (38, 4), "E11_1_warp": (120, 5)}.get(earlier.get("route"))
            warp = cannon is not None
            if warp and (earlier["cell"] != cannon[0] or any(snapshot[2312:2512])
                         or story["story_block"](chip)[0x20] != cannon[1]):
                ap.error("Unexpected cannon replay or destination")
            if ((not warp and not earlier["earned"] & 24) or snapshot[2312 + earlier["cell"]] != earlier["earned"]
                    or chip != previous.read_bytes()
                    or hashlib.sha256(story["story_block"](chip)).hexdigest() != earlier["story_sha256"]):
                ap.error("Unverified local prefix at " + earlier["course"])
        seed = {"course": earlier["course"], "story_sha256": earlier["story_sha256"]}
        courses = courses[offset:]
    if not a.verify_only:
        a.out.mkdir(parents=True, exist_ok=True)
    record = a.out / "verified.jsonl"
    done = [json.loads(x) for x in record.read_text().splitlines()] if record.exists() else []
    if len(done) > len(courses):
        ap.error("Local chain shorter than previous network run")
    if a.verify_only and len(done) != len(courses):
        ap.error("Incomplete network chain")
    results = []
    for index, course in enumerate(courses):
        name = course["course"]
        destination = {"B10_1_warp": 5, "E11_1_warp": 6}.get(course.get("route"))
        warp = destination is not None
        local = a.local / name
        trace = local / "inputs.txt"
        checksum = hashlib.sha256(trace.read_bytes()).hexdigest()
        origin = {"local_guest": seed} if seed and index == 0 else {}
        if index < len(done):
            ref = done[index]
            if ref.get("local_guest") != origin.get("local_guest"):
                ap.error("Existing run has a different starting story")
            if ref["local"] != course or ref["input_sha256"] != checksum or ref["delay"] != a.delay:
                ap.error("Existing run differs from these routes")
            base = a.out / ref["folder"]
        else:
            timer = next(json.loads(line.split(" ", 2)[2])["course_limit"]
                         for line in (local / "run.txt").read_text().splitlines()
                         if line.startswith("step ") and '"kind":3,' in line)
            cmd = [sys.executable, "-I", TOOLS/"check_coop_story.py", a.editor, a.rom,
                   "--players", "4", "--out", a.out, "--campaign", a.campaign,
                   "--same-pack", a.patched, "--timer", str(timer), "--trace", trace,
                   "--course-cell", str(course["cell"]), "--delay", a.delay]
            if a.reuse_mount:
                cmd.extend(["--reuse-mount", a.reuse_mount])
            if previous:
                cmd.extend(["--rehost", previous])
            if warp:
                cmd.extend(["--warp-guest", local / "guest.sav"])
            if course.get("route", "").endswith("_secret"):
                cmd.append("--secret")
            if course["earned"] & 7:
                cmd.extend(["--coins", str(course["earned"] & 7)])
            log = a.out / f"{index:03}-{name}.log"
            print("Starting", name, log, flush=True)
            with log.open("wb") as stream:
                subprocess.run(cmd, stdout=stream, stderr=subprocess.STDOUT,
                               creationflags=story["FLAGS"], check=True)
            base = Path(log.read_text().splitlines()[0].removeprefix("Test folder "))
            if base.parent.resolve() != a.out.resolve():
                raise RuntimeError("Unexpected test folder")
        metrics = {}
        for peer in PEERS:
            root = base / peer
            files = list((root/"user/saves/newer_ds/stories").glob("*.sav"))
            if previous and peer == "host":
                files = [p for p in files if p.name != "0000000000000001.sav"]
            if len(files) != 1:
                raise RuntimeError(f"{name} {peer} expected one new story")
            digest = hashlib.sha256(story["story_block"](files[0].read_bytes())).hexdigest()
            if digest != course["story_sha256"]:
                raise RuntimeError(f"{name} {peer} differs from local replay")
            text = (root/"peer.log").read_text(errors="replace")
            stats = re.findall(r"corrections (\d+) differences (\d+) repairs (\d+) waits (\d+)", text)
            proof = f"confirmed cannon flight to World {destination} with no exit credit" if warp else "confirmed session credit"
            if not stats or "finished, 0 failed" not in text or proof not in text:
                raise RuntimeError(f"{name} {peer} incomplete evidence")
            corrections, differences, repairs, waits = map(int, stats[-1])
            if differences or repairs:
                raise RuntimeError(f"{name} {peer} desynchronized")
            metrics[peer] = dict(corrections=corrections, waits=waits)
            if peer == "guest":
                previous = files[0]
        if index >= len(done):
            with record.open("a", encoding="ascii") as stream:
                print(json.dumps(dict(local=course, folder=base.name, delay=a.delay,
                                      input_sha256=checksum, peers=metrics, **origin)), file=stream)
        elif metrics != done[index]["peers"]:
            raise RuntimeError(f"{name} recorded statistics changed")
        # Explicitly allow only the public verification fields. Never export
        # private profiles, absolute paths, room identifiers or the save data.
        public = {key: course[key] for key in ("course", "cell", "areas", "earned", "story_sha256")}
        if "route" in course:
            public["route"] = course["route"]
        results.append(dict(**public, delay=a.delay, input_sha256=checksum, peers=metrics, **origin))
        print("Verified", name, digest, flush=True)
    if a.report:
        with a.report.open("x", encoding="ascii") as report:
            for row in results:
                print(json.dumps(row), file=report)


if __name__ == "__main__":
    main()
