"""Compare the native map adapter and stock C++ tables with a player's 1.19 image.

Run with an unmounted, locally patched .nds and a C++ compiler. No ROM contents
are installed or written out. This checks tables and routing, not playthroughs.
"""
import argparse
import hashlib
import json
from pathlib import Path
import re
import struct
import subprocess
import sys
import tempfile

sys.path.insert(0, str(Path(__file__).resolve().parent))
from ndsrom import Rom, blz
from newer_route_guide import make_guide

ROOT = Path(__file__).resolve().parents[1]
SOURCE = (ROOT / "core/game/src/ov008/world_map_scene.cpp").read_text()
SHA119 = "85ebd2cefe2eb56ae1b97bbcc562025bff0dcbe4073a4140a92f919b87fe09f6"


def declaration(name):
    match = re.search(r"\b" + name + r"\[(\d+)\]\s*=\s*\{(.*?)\};", SOURCE, re.S)
    if not match:
        raise ValueError(f"Missing native map data for {name}")
    return int(match[1]), match[2]


def check(image, compiler):
    if hashlib.sha256(image.read_bytes()).hexdigest() != SHA119:
        raise ValueError("Expected a locally patched US 1.19 image before mounting")
    rom = Rom(image)
    arm, _, base, _ = struct.unpack_from("<4I", rom.d, 0x20)
    table = struct.unpack_from("<I", rom.d, 0x50)[0]
    _, address, _, _, _, _, file_id, flags = struct.unpack_from("<8I", rom.d, table + 8 * 32)
    overlay = rom.file_by_id(file_id)
    if flags & 0x01000000:
        overlay = blz(overlay)

    def read(fmt, ptr):
        if ptr < address:
            return struct.unpack_from("<" + fmt, rom.d, arm + ptr - base)
        return struct.unpack_from("<" + fmt, overlay, ptr - address)

    source = ['#include "newer_map_routes.h"', 'using namespace newer::map119;',
              'struct Reveal {u8 paths[2][4]; u16 focus[2]; int x,y,z;};',
              'int main() { ActiveRoutes routes[2] = {};']
    worlds = []
    total = courses = paths = secrets = 0
    for world, destination in enumerate([2, 3, 4, 5, 7, 8, 8, 8]):
        prefix = f"gWorld{world + 1}"
        nodes, edges, _, reveals, _, _, _, scripts, count, size = read("8I2H", 0x020E79C4 + 40 * world)
        worlds.append(dict(world=world + 1, castle_to=destination if world < 7 else None,
                           paths=[], nodes=[]))
        total += count
        paths += size
        source.append(f"{{ if (after_castle({world}) != {destination-1}) return 1;")
        checks = []
        for node in range(count):
            ptr, flat, camera, kind, bits = read("IHBBH", nodes + 12 * node)
            courses += bits & 1
            name = prefix + f"Node{node}Exits"
            length, native = declaration(name)
            source.append(f"WorldMapNodeExit {name}[{length}] = {{{native}}};")
            neighbors = []
            for index in range(length):
                target, path, direction = read("BBH", ptr + index * 4)
                if target != 255 and (target >= count or path >= size):
                    raise ValueError(f"{name} has invalid destination or path")
                if target != 255:
                    button = "A" if direction & 16 else ("Down", "Right", "Up", "Left")[direction & 3]
                    neighbors.append(dict(to=target, path=path, button=button))
                edge = f"{name}[{index}]"
                checks.append(f"if ({edge}.mDestinationNodeIndex != {target} || "
                              f"{edge}.mPathIndex != {path} || {edge}.mExitBits != {direction}) return 2;")
            if target != 255:
                raise ValueError(f"Missing end for {name}")
            checks.append(f"if (active[{node}].mFlatItemIndex != {flat} || active[{node}].mKind != {kind} || "
                          f"active[{node}].mCameraNodeIndex != {camera} || active[{node}].mBits != {bits}) return 3;")
            row = read("8B2H3i", reveals + node * 24)
            distinct = any(row[4:8]) and row[4:8] != row[:4]
            if distinct:
                secrets += 1
            category = ("start" if node == 0 else "course" if bits & 1 else "cannon" if kind == 16
                        else "junction" if bits & 256 else "pipe" if kind == 15 else "other")
            worlds[-1]["nodes"].append(dict(node=node, kind=category, icon=kind, flat=flat,
                 normal_paths=[i for i in row[:4] if i], secret_paths=[i for i in row[4:8] if i] if distinct else [],
                 neighbors=neighbors))
            for idx, path in enumerate(row[:8]):
                checks.append(f"if (r[{node}].paths[{idx//4}][{idx%4}] != {path}) return 4;")
            for i, target in enumerate(row[8:10]):
                if (world, node, i, target) == (4, 7, 0, 25):
                    target = 8  # invalid focus in 1.19, fall back to next unlocked course
                if target >= count:
                    raise ValueError("Invalid camera target")
                checks.append(f"if (reveal_focus({world},{node},{i},r[{node}].focus[{i}]) != {target}) return 5;")
        source.append(f"WorldMapNode n[{count}] = {{{declaration(prefix+'Nodes')[1]}}};")
        source.append(f"Reveal r[{count}] = {{{declaration(prefix+'NodePositionsAndReveals')[1]}}};")
        source.append(f"WorldMapPath p[{size}] = {{{declaration(prefix+'Paths')[1]}}};")
        for index in range(size):
            animation, cost, mask = read("BBB", edges + 4 * index)
            worlds[-1]["paths"].append(dict(path=index, cost=cost if mask & 2 else 0))
            checks.append(f"if (p[{index}].mAnimationIndex != {animation} || p[{index}].mRequiredCount != {cost} || "
                          f"p[{index}].mBits != {mask}) return 6;")
        script_count, native_scripts = declaration(prefix+"ScriptPairs")
        for index in range(script_count):
            name = prefix + f"ScriptPair{index}"
            length, native = declaration(name)
            source.append(f"u8 {name}[{length}] = {{{native}}};")
            ptr, = read("I", scripts + 4 * index)
            for offset in range(0, 32, 2):
                path, bits = read("BB", ptr + offset)
                checks.append(f"if (s[{index}][{offset}] != {path} || s[{index}][{offset+1}] != {bits}) return 7;")
                if path == 255:
                    break
            else:
                raise ValueError("Missing script terminator")
        source.append(f"u8 *original[] = {{{native_scripts}}}; u8 **s = original; WorldMapNode *active = n;")
        source.append(f"routes[{int(world == 7)}].select({world}, active, {count}, s);")
        source.extend(checks)
        source.append("}")
    source.append("return routes[0].nodes[8].mKind != 5 || routes[1].nodes[11].mKind != 9; }")
    if courses != 80 or secrets != 16:
        raise ValueError("Unexpected course or secret reveal count")
    with tempfile.TemporaryDirectory() as tmp:
        exe = Path(tmp) / "check_map.exe"
        subprocess.run([compiler, "-std=c++98", "-Icore/game/include", "-Icore/coop", "-x", "c++", "-",
                        "-o", exe], cwd=ROOT, input="\n".join(source), text=True, check=True)
        status = subprocess.run([exe], cwd=tmp).returncode
        if status:
            raise ValueError(f"Native route check failed with code {status}")
    print(f"8 maps, {total} nodes, {paths} paths, {courses} course nodes, {secrets} distinct secret "
          "reveals, camera targets and travel scripts checked. No gameplay simulated.")
    return make_guide(ROOT, rom, worlds)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("image", type=Path)
    parser.add_argument("--compiler", default="clang++")
    parser.add_argument("--guide", type=Path, help="Write a private route plan to a new JSON file")
    args = parser.parse_args()
    guide = check(args.image, args.compiler)
    if args.guide:
        with args.guide.open("x", encoding="utf-8") as output:
            json.dump(guide, output, indent=2)
            output.write("\n")
