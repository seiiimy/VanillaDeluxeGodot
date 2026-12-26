"""Non-Xcode link probes for a staged iOS project. Never a signing or launch test."""
import argparse
import json
from pathlib import Path
import struct
import subprocess
import sys

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "core/portable"))
from native import tool


def symbols(obj, *flags):
    return set(subprocess.check_output([tool("llvm-nm"), "-g", "-j", *flags, obj],
                                       text=True, stderr=subprocess.DEVNULL).splitlines())


def archive_architectures(path):
    # Read the fat header or actual archive members, never just the plist.
    cpus = set()
    with path.open("rb") as f:
        head = f.read(8)
        if head[:4] == b"\xca\xfe\xba\xbe":
            for _ in range(struct.unpack(">I", head[4:])[0]):
                cpus.add(struct.unpack(">5I", f.read(20))[0])
        elif head == b"!<arch>\n":
            while True:
                member = f.read(60)
                if not member:
                    break
                size = int(member[48:58])
                end = f.tell() + ((size + 1) & ~1)
                if member.startswith(b"#1/"):
                    f.seek(int(member[3:16]), 1)
                magic, cpu = struct.unpack("<II", f.read(8))
                if magic == 0xfeedfacf:
                    cpus.add(cpu)
                f.seek(end)
    return sorted({0x1000007:"x86_64", 0x100000c:"arm64"}[cpu] for cpu in cpus)


def probe(folder, report):
    report.parent.mkdir(parents=True, exist_ok=True)
    pbx = (folder / "VD104.xcodeproj/project.pbxproj").read_text()
    if pbx.count("-Wl,-u,_vd_init -Wl,-exported_symbol,_vd_init") != 2:
        raise RuntimeError("The app must retain and export its GDExtension entry point")
    summary = {"note": "The SDK is absent. These are partial ld64.lld links with dynamic lookup for Apple dependencies.", "probes": []}
    for sim in (False, True):
        target = "ios-simulator" if sim else "ios"
        variant = "ios-arm64_x86_64-simulator" if sim else "ios-arm64"
        single = "ios-arm64-simulator" if sim else "ios-arm64"
        engine = folder / "VD104.xcframework" / variant / "libgodot.a"
        extension = folder / "VD104/dylibs/bin/VDCore.xcframework" / single / "libvd.a"
        access = folder / "AccessKit.xcframework" / single / "libaccesskit.a"
        molten = folder / "MoltenVK.xcframework" / variant / "libMoltenVK.a"
        probe = report.parent / (target + "-probe")
        archs = archive_architectures(engine)
        full = "arm64" in archs
        if not full and (not sim or not (folder / "prepare-simulator.command").exists()):
            raise RuntimeError(f"Missing {target} arm64 engine")
        inputs = [engine, extension, access, molten] if full else [extension]
        mode = ["-e", "_main", "-exported_symbol", "_vd_init"] if full else ["-dylib"]
        subprocess.run([tool("ld64.lld"), "-arch", "arm64", "-platform_version", target, "15.0", "17.0",
                        "-fatal_warnings", "-u", "_vd_init", *mode, "-undefined", "dynamic_lookup",
                        "-ignore_auto_link", "-o", probe, *inputs], check=True)
        defined = symbols(probe, "--defined-only")
        external = symbols(probe, "-u")
        leftovers = [s for s in external if s.startswith(("_vd_", "_w2c_", "_wasm_rt_", "_godot_", "_accesskit_"))]
        exports = subprocess.check_output([tool("llvm-objdump"), "--macho", "--exports-trie", probe], text=True)
        if leftovers or "_vd_init" not in defined or "_vd_init" not in exports.split():
            raise RuntimeError(f"Missing entry points or unresolved internal references: {leftovers}")
        with probe.open("rb") as f:
            header = f.read(65536)
        pos, platform, entry = 32, None, 0
        if struct.unpack_from("<II", header) != (0xfeedfacf, 0x100000c):
            raise RuntimeError("Not an arm64 Mach-O")
        for _ in range(struct.unpack_from("<I", header, 16)[0]):
            tag, length = struct.unpack_from("<II", header, pos)
            # The exported-symbol list intentionally makes _main local.
            # LC_MAIN records the actual entry offset used by the loader.
            if tag == 0x80000028:
                entry = struct.unpack_from("<Q", header, pos+8)[0]
            if tag == 0x32:
                platform = struct.unpack_from("<I", header, pos+8)[0]
            pos += length
        if full and not (0 < entry < probe.stat().st_size):
            raise RuntimeError("Missing or invalid Apple executable entry point")
        if platform != (7 if sim else 2):
            raise RuntimeError("Wrong Apple platform code")
        row = dict(target=target, arch="arm64", platform=platform, engine_archs=archs,
                   libraries=[p.name for p in inputs], defined=len(defined), dynamic_lookup=len(external),
                   main=bool(entry), entry_offset=entry, vd_init=True, requires_simulator_engine_build=not full)
        print(json.dumps(row), flush=True)
        summary["probes"].append(row)
    report.write_text(json.dumps(summary, indent=2) + "\n")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("folder", type=Path)
    parser.add_argument("report", type=Path)
    args = parser.parse_args()
    probe(args.folder, args.report)
