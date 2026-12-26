"""Check the five World 1 exports in core/build/portable/out/trial."""
import argparse
from hashlib import sha256
import json
from pathlib import Path
import plistlib
import struct
import sys
from tempfile import TemporaryDirectory
from zipfile import ZipFile

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tools/package"))
import check
import package

OUT = ROOT / "core/build/portable/out/trial"


def unpack(blob):
    # A standalone PCK has the same layout as a pack at the end of a binary.
    return check.read_pack(blob + struct.pack("<Q", len(blob)) + b"GDPC")[0]


def require(ok, what):
    if not ok:
        raise ValueError(what)


def packs():
    ios = OUT / "ios"
    plist = plistlib.loads((ios / "VDTrial/VDTrial-Info.plist").read_bytes())
    require(plist["UIFileSharingEnabled"] and plist["LSSupportsOpeningDocumentsInPlace"], "iOS Files")
    icons = ios / "VDTrial/Images.xcassets/AppIcon.appiconset"
    for item in json.loads((icons / "Contents.json").read_text())["images"]:
        require((icons / item["filename"]).stat().st_size > 0, item)
    require((ios / "VDTrial.xcodeproj/project.pbxproj").is_file(), "Xcode project")
    for arch in ("ios-arm64", "ios-arm64_x86_64-simulator"):
        require((ios / "VDTrial.xcframework" / arch / "libgodot.a").is_file(), arch)
    yield "iOS", unpack((ios / "VDTrial.pck").read_bytes())
    with ZipFile(OUT / "android/VD-trial-Android.apk") as apk:
        require(not apk.testzip(), "APK integrity")
        for arch in ("x86_64", "arm64-v8a"):
            require(any(n.startswith("lib/" + arch + "/") and n.endswith(".so") for n in apk.namelist()), arch)
        yield "Android", {n[7:]: apk.read(n) for n in apk.namelist() if n.startswith("assets/") and not n.endswith("/")}
    with ZipFile(OUT / "macos/VD-trial-Mac.zip") as mac:
        require(not mac.testzip(), "Mac zip integrity")
        binary = mac.read(next(n for n in mac.namelist() if "/Contents/MacOS/" in n and not n.endswith("/")))
        magic, count = struct.unpack_from(">II", binary)
        require(magic == 0xcafebabe, "macOS universal binary")
        cpus = {struct.unpack_from(">I", binary, 8 + 20 * i)[0] for i in range(count)}
        require({0x01000007, 0x0100000c} <= cpus, "macOS ARM64 + x86_64")
        yield "macOS", unpack(mac.read(next(n for n in mac.namelist() if n.endswith(".pck"))))
    elf = (OUT / "linux/VD-trial-Linux.x86_64").read_bytes()
    require(elf[:5] == b"\x7fELF\x02" and elf[18:20] == b">\x00", "Linux x86_64")
    yield "Linux", check.read_pack(elf)[0]
    require((OUT / "web/index.wasm").read_bytes()[:4] == b"\x00asm", "web wasm")
    yield "Web", unpack((OUT / "web/index.pck").read_bytes())


def play_packs(godot, rom):
    """Use the host editor as a test harness for the exact packed game scripts."""
    with TemporaryDirectory(dir=OUT.parent.parent) as scratch:
        scratch = Path(scratch)
        package.WORK = scratch
        mac_pack = scratch / "mac.pck"
        with ZipFile(OUT / "macos/VD-trial-Mac.zip") as mac:
            mac_pack.write_bytes(mac.read(next(n for n in mac.namelist() if n.endswith(".pck"))))
        with ZipFile(OUT / "android/VD-trial-Android.apk") as apk:
            for name in apk.namelist():
                if name.startswith("assets/"):
                    apk.extract(name, scratch)
        for pack in (mac_pack, scratch / "assets/assets.sparsepck", OUT / "ios/VDTrial.pck",
                     OUT / "linux/VD-trial-Linux.x86_64", OUT / "web/index.pck"):
            code, bad, log = package.engine(godot, "--main-pack", pack, "--script",
                                            Path(__file__).with_name("smoke.gd").resolve(), "--", rom.resolve(), timeout=60)
            require(code == 0 and not bad and "TRIAL PASS" in log, (pack.name, bad[:3], log[-500:]))
            print(pack.name, "host gameplay test passed", flush=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--rom", type=Path, help="Also compare resource data against a local ROM")
    parser.add_argument("--godot", help="Also play each exported pack in this host editor with --rom")
    args = parser.parse_args()
    compare = check.RomCompare(args.rom) if args.rom else None
    seen = set()
    words = check.words_to_forbid([str(ROOT)])
    for platform, files in packs():
        for needed in ("trial_pad.gdc", "scripts/port/world_1_1.gdc", "scripts/port/rom_loader.gdc", "project.binary"):
            require(files.get(needed), f"Missing {needed} on {platform}")
        fresh = []
        for name, data in files.items():
            android_metadata = platform == "Android" and name in ("assets.sparsepck", "_cl_")
            require(android_metadata or check.PACKED.search(name) or name.endswith(".glslinc") or name == "icon.svg" or
                    (name.startswith(".godot/imported/icon.svg-") and name.endswith(".ctex")), name)
            require(not name.endswith(".gdextension"), name)
            digest = sha256(data).digest()
            if digest not in seen:
                seen.add(digest)
                fresh.append(data)
        body = b"\0".join(fresh)
        require(not check.find_words(body, words), platform + " contains a local identifier")
        for key, magic in check.MAGIC.items():
            require(magic not in body, platform + " contains " + key)
        if compare:
            require(not compare.find(body), platform + " contains matching ROM chunks")
        print(platform, len(files), "resources checked", flush=True)
    print(len(seen), "distinct resources, ROM comparison", "passed" if compare else "skipped")
    if args.godot:
        if not args.rom:
            parser.error("--godot requires --rom")
        play_packs(args.godot, args.rom)


if __name__ == "__main__":
    main()
