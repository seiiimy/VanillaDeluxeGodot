"""Run the exported PlayView on four-seat native entry samples. No gameplay or GPU claims."""
import argparse
import csv
import json
import os
from pathlib import Path
import subprocess
import tempfile


def samples(directory):
    ledger = Path(__file__).resolve().parents[2] / "docs/NEWER_FOUR_PLAYER.csv"
    with ledger.open(encoding="utf-8-sig") as f:
        expected = {r["area"] for r in csv.DictReader(f)}
    frames = {}
    with (directory / "results.csv").open(encoding="utf-8-sig") as f:
        for row in csv.DictReader(f):
            name = row["area"]
            if name not in expected or name in frames or row["entry_check"] != "pass":
                raise ValueError(f"Unexpected, repeated or failed entry {name}")
            with (directory / (name + ".txt")).open(encoding="utf-8") as log:
                line = next((s for s in log if s.startswith("step 800 ")), None)
            if not line:
                raise ValueError(f"No step 800 for {name}")
            frame = json.loads(line.split(" ", 2)[2])
            course = frame["course"]
            if (not frame["newer"] or frame["together"] != 4 or frame["kind"] != 3
                    or sorted(p["slot"] for p in frame["players"]) != [0, 1, 2, 3]
                    or course != json.loads(row["observed"]) or course[3] != int(row["flat_index"])
                    or name != f"{chr(65 + course[0])}{course[1]+1:02d}_{course[2]+1}"):
                raise ValueError(f"Wrong level or player count for {name}")
            frames[name] = frame
    if len(frames) != 80 or set(frames) != expected:
        raise ValueError("Expected all 80 Newer DS course samples")
    return frames


# A scene lets Godot initialize the game's autoloads before resolving the exported classes.
PROBE = """extends Node

class RecordedGame extends GameSource:
    var frame: Dictionary
    var owns_view := false
    func state() -> Dictionary: return frame
    func draws_itself() -> bool: return owns_view
    func main_size() -> Vector2: return Vector2(256, 192)

func _ready():
    call_deferred("check_layouts")

func check_layouts():
    UiSettings.set_defaults()
    var frames = JSON.parse_string(FileAccess.get_file_as_string(OS.get_environment("VD_LAYOUT_DATA")))
    var v = PlayView.new()
    add_child(v)
    v.set_anchors_preset(Control.PRESET_TOP_LEFT)
    var source = RecordedGame.new()
    v.game = source
    var total := 0
    for style in [UiStyles.DELUXE, UiStyles.HYBRID, UiStyles.WIIU, UiStyles.WIDE, UiStyles.NEW_UI, UiStyles.ORIGINAL]:
        UiStyles.use(style)
        for hd in ([true, false] if style in [UiStyles.DELUXE, UiStyles.HYBRID, UiStyles.WIIU] else [false]):
            source.owns_view = hd
            for window in [Vector2(1280,720), Vector2(1920,1080), Vector2(2560,1080)]:
                v.size = window
                for course in frames:
                    source.frame = frames[course]
                    v.st.update(source.frame)
                    v.arrange()
                    var single = v.place.main.has_area() and Rect2(Vector2.ZERO, window).encloses(v.place.main) and (v.own or v.top.visible) and not v.bottom.visible and not v.low.visible and not v.place.sub.has_area() and v.place.hud in ["over", "side"]
                    var both = v.top.visible and (v.bottom.visible or v.low.visible)
                    if v.st.scene != "level" or v.st.sub != "panel" or v.own != hd or not (both if style == UiStyles.ORIGINAL else single):
                        push_error("Unexpected layout %s %s %s %s" % [course, UiStyles.IDS[style], window, v.place])
                        get_tree().quit(1)
                        return
                    total += 1
            print("CHECKED ", UiStyles.IDS[style], " own=",hd, " courses=",frames.size(), " windows=3")
    v.free()
    print("LAYOUT PASS ",total)
    get_tree().quit(0)
"""


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("godot", type=Path)
    parser.add_argument("exe", type=Path, help="Freshly extracted Windows beta with embedded game pack")
    parser.add_argument("entries", type=Path, help="Directory with results.csv and four-player entry logs")
    args = parser.parse_args()
    exe = args.exe.resolve(strict=True)
    with tempfile.TemporaryDirectory(prefix="beta-layout-") as tmp:
        profile = Path(tmp)
        script = profile / "layout.gd"
        script.write_text(PROBE, encoding="utf-8")
        scene = profile / "layout.tscn"
        scene.write_text('[gd_scene load_steps=2 format=3]\n'
                         f'[ext_resource type="Script" path="{script.as_posix()}" id="1"]\n'
                         '[node name="Probe" type="Node"]\nscript=ExtResource("1")\n', encoding="utf-8")
        data = profile / "entries.json"
        data.write_text(json.dumps(samples(args.entries)), encoding="utf-8")
        log = profile / "probe.log"
        env = {k: v for k, v in os.environ.items() if not k.startswith("VD_")}
        env.update(VD_LAYOUT_DATA=str(data), VD_MUTE="1", VD_NO_USB="1", APPDATA=tmp, LOCALAPPDATA=tmp)
        proc = subprocess.run([args.godot.resolve(strict=True), "--headless", "--audio-driver", "Dummy",
                               "--main-pack", exe, "--log-file", log, scene, "--quit-after", "120"],
                              cwd=exe.parent, env=env, capture_output=True, timeout=120,
                              creationflags=0x08004000 if os.name == "nt" else 0)
        text = log.read_text(encoding="utf-8", errors="replace") if log.exists() else proc.stderr.decode(errors="replace")
        print(text)
        if (proc.returncode or "LAYOUT PASS 2160" not in text
                or "ERROR:" in text.replace("ERROR: Failed to read the root certificate store.", "")):
            raise SystemExit("Exported layout check failed")


if __name__ == "__main__":
    main()
