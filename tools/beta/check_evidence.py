"""Check historical normal-exit evidence against the current controller files.

This does not play a course or establish a clear on the current build.
"""
import csv
import hashlib
import json
from pathlib import Path
import re
import runpy
import tempfile

TOOLS = Path(__file__).resolve().parents[1]
DOCS = TOOLS.parent / "docs"


def validate():
    expand = runpy.run_path(str(TOOLS / "check_coop_story.py"))["expand_route"]
    with (DOCS / "NEWER_FOUR_PLAYER.csv").open(encoding="utf-8-sig") as stream:
        rows = list(csv.DictReader(stream))
    courses = {row["area"] for row in rows}
    if len(rows) != 80 or len(courses) != 80:
        raise ValueError("Expected 80 distinct courses")
    claimed = {row["area"] for row in rows if row["normal_exit_network"] == "pass"}
    cells = {r["area"]: (int(r["world"]) - 1) * 25 + int(r["map_node"]) for r in rows}
    starts = {r[-1]: r[3] for r in runpy.run_path(str(TOOLS / "check_campaign_matrix.py"))["COURSES"]}
    if courses != set(starts) or len(set(cells.values())) != 80:
        raise ValueError("Expected every campaign course and unique save cells")
    matches = set()
    with tempfile.TemporaryDirectory() as temp:
        for report in sorted(DOCS.glob("NEWER*NETWORK*.jsonl")):
            for line in report.read_text(encoding="utf-8").splitlines():
                row = json.loads(line)
                if not row.get("earned", 0) & 8:
                    continue
                course = row["course"]
                if set(row.get("peers", {})) != {"host", "guest", "guest2", "guest3"}:
                    continue
                name = row.get("route", course)
                if course not in courses or not (name == course or name.startswith(course + "_")):
                    raise ValueError(f"Unexpected course or route in {report.name}")
                if row.get("cell") != cells[course] or row.get("areas", [])[:1] != [starts[course]]:
                    raise ValueError(f"Wrong save cell or entrance for {course} in {report.name}")
                if not re.fullmatch("[0-9a-f]{64}", row.get("story_sha256", "")):
                    raise ValueError(f"Missing saved story hash for {course}")
                if course == "H12_1" and row["areas"] != [173, 174, 173, 175, 184, 140]:
                    raise ValueError("Final castle evidence lacks the full rescue and credits route")
                path = TOOLS / "routes" / (name + ".txt")
                if path.parent != TOOLS / "routes" or not path.is_file():
                    continue
                # Native recordings use LF even on Windows.
                trace = expand(path, Path(temp), 4).read_text(encoding="ascii").encode("ascii")
                if hashlib.sha256(trace).hexdigest() == row["input_sha256"]:
                    matches.add(course)
    if matches != claimed:
        raise ValueError(f"Table and recordings disagree on {sorted(matches ^ claimed)}")
    print(f"{len(matches)}/80 historical four-profile normal exits have matching inputs.")
    print("Unverified", sorted(courses - matches))


if __name__ == "__main__":
    validate()
