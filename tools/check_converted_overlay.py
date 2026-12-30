"""Regression for converted overlay 0 overlapping overlay 1. Uses a synthetic US-derived fixture."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import struct
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]
FLAGS = 0x08004000 if os.name == "nt" else 0
GENERATOR = """extends Node
func _ready():
    var image = FileAccess.get_file_as_bytes(OS.get_environment("VD_ROM"))
    image[15] = 67  # Set A2DC on the private in-memory copy only.
    var converted = RomVersions.to_usa(image)
    if not converted.ok:
        get_tree().quit(1)
        return
    var data: PackedByteArray = converted.bytes
    var ofs = data.decode_u32(0x50)
    var distance = data.decode_u32(ofs+36)-data.decode_u32(ofs+4)
    var length = data.decode_u32(ofs+8)
    var bss = data.decode_u32(ofs+12)
    if distance <= 0 or length + bss > distance:
        get_tree().quit(1)
        return
    data.encode_u32(ofs+12, distance + 32 - length)
    var out = FileAccess.open(OS.get_environment("VD_FIXTURE"), FileAccess.WRITE)
    out.store_buffer(data)
    out.close()
    get_tree().quit(0)
"""


def check(fixture, folder, env):
    data = fixture.read_bytes()
    table = struct.unpack_from("<I", data, 0x50)[0]
    start, length, bss = struct.unpack_from("<III", data, table + 4)
    second = struct.unpack_from("<I", data, table + 36)[0]
    if data[0x1f8:0x1fc] != b"VDX1" or start + length + bss != second + 32:
        raise ValueError("Missing converted image marker or 32-byte overlap")
    pad = folder / "menu.txt"
    pad.write_text("@9 310 318 RIGHT\n@9 425 434 A\n@9 535 544 A\n", encoding="ascii")
    cmd = [ROOT / "core/build/coop_test.exe", fixture, "--mode", "campaign", "--start", "map",
           "--story", "--players", "4", "--no-draw", "--steps", "850", "--log", "25", "--p", pad]
    run = subprocess.run(cmd, cwd=folder, capture_output=True, env=env, creationflags=FLAGS, timeout=160)
    states = [json.loads(s.split(b" ", 2)[2]) for s in run.stdout.splitlines()
              if s.startswith(b"step ") and b" {" in s]
    if (run.returncode or not states or states[0]["kind"] != 9 or states[-1].get("course") != [0, 0, 0, 0]
            or states[-1]["kind"] != 3 or len(states[-1]["players"]) != 4 or states[-1].get("newer", False)
            or b"end: step 850 scene 3" not in run.stdout or b"0 bad rollbacks" not in run.stdout):
        raise RuntimeError(f"Could not enter original 1-1: {run.stdout[-400:]!r} {run.stderr[-300:]!r}")
    print("Synthetic 32-byte overlay overlap passed on the original map and four-seat 1-1 entry.")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("godot", type=Path)
    parser.add_argument("rom", type=Path)
    args = parser.parse_args()
    rom = args.rom.resolve(strict=True)
    if hashlib.sha256(rom.read_bytes()).hexdigest() != "9f67fef1b4c73e966767f6153431ada3751dc1b0da2c70f386c14a5e3017f354":
        parser.error("Requires the original US game")
    with tempfile.TemporaryDirectory(prefix="overlay-") as tmp:
        folder = Path(tmp)
        script = folder / "fixture.gd"
        script.write_text(GENERATOR, encoding="utf-8")
        scene = folder / "probe.tscn"
        scene.write_text('[gd_scene load_steps=2 format=3]\n'
                         f'[ext_resource type="Script" path="{script.as_posix()}" id="1"]\n'
                         '[node name="Probe" type="Node"]\nscript=ExtResource("1")\n', encoding="utf-8")
        fixture = folder / "test.nds"
        env = {k: v for k, v in os.environ.items() if not k.startswith("VD_")}
        env.update(VD_ROM=str(rom), VD_FIXTURE=str(fixture), APPDATA=tmp, LOCALAPPDATA=tmp,
                   VD_NO_USB="1", VD_MUTE="1", SDL_AUDIODRIVER="dummy")
        log = folder / "prepare.log"
        result = subprocess.run([args.godot.resolve(strict=True), "--headless", "--audio-driver", "Dummy",
                                 "--log-file", log, "--path", ROOT, scene, "--quit-after", "30"],
                                cwd=ROOT, env=env, capture_output=True, creationflags=FLAGS, timeout=120)
        if result.returncode or not fixture.is_file():
            raise RuntimeError(log.read_text(errors="replace")[-900:] if log.exists() else result.stderr)
        check(fixture, folder, env)


if __name__ == "__main__":
    main()
