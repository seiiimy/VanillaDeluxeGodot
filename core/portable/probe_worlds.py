"""Run instruction checks, separate from actual Apple application tests."""
import argparse
import hashlib
import json
from pathlib import Path
import subprocess as sp

from apple_probe import ORIGIN, PLATFORMS, ROOT, WORK
from native import HERE, base, ndk, tool, wabt
from tape import payload

TESTS = base.parent / "verification"
FIRST = "d1a7f2e787628ec5013b3977201ed5865185008aafabd4f635ac7b97d0f2ff8f"
FLAGS = ["-DWASM_RT_USE_MMAP=0", "-DWASM_RT_MEMCHECK_BOUNDS_CHECK=1",
         "-DWASM_RT_STACK_DEPTH_COUNT=1"]
WSL = ["wsl.exe", "-d", "Ubuntu-24.04", "--", "nice", "-n", "17"]


def rel(path):
    return path.relative_to(ROOT).as_posix()


def sections(folder):
    start = ORIGIN + int((folder / "data-offset.txt").read_text())
    return ["--section-start=.vdcode="+hex(ORIGIN), "--section-start=.vddata="+hex(start)]


def intel_build(folder, source, name):
    sp.run(WSL + ["gcc", "-O2", "-no-pie", "-pthread", *FLAGS,
                 "-I"+rel(base/"native"), "-I"+rel(HERE), "-I"+rel(wabt/"include"),
                 rel(HERE/source), rel(folder/"sections.S"), rel(folder/"sys.c"),
                 rel(folder/"addresses.ld"), "-Wl,"+",".join(sections(folder)),
                 "-o", rel(folder/name)], check=True)


def arm_build(folder, platform):
    lib = ndk / "sysroot/usr/lib/aarch64-linux-android"
    runtime = ndk / "lib/clang/21/lib/linux/libclang_rt.builtins-aarch64-android.a"
    obj = folder/"suite.o"
    sp.run([tool("clang"), "-O2", "-target", "aarch64-linux-android24",
            "--sysroot="+str(ndk/"sysroot"), "-DVD_SAMPLE_RENDER", *FLAGS,
            "-I"+str(base.parent/"arm-codegen/native"), "-I"+str(wabt/"include"),
            "-I"+str(HERE), "-c", HERE/"course_test.c", "-o", obj], check=True)
    if platform == "android-arm64":
        target = base/platform
        extra = [target/"console.o", *target.glob("vd_*.o"), *target.glob("wasm*.o")]
    else:
        extra = [folder/"sections.o", folder/"sys.o", folder/"addresses.ld", *sections(folder)]
    sp.run([tool("ld.lld"), "-static", lib/"24/crtbegin_static.o", obj, *extra,
            "--start-group", lib/"libc.a", lib/"libm.a", lib/"libdl.a", runtime, "--end-group",
            lib/"24/crtend_android.o", "-o", folder/"suite"], check=True)


def guest_cmd(path, platform):
    adb = [base.parent/"sdk/platform-tools/adb.exe", "-s", "emulator-5588"]
    if sp.check_output(adb+["emu", "avd", "name"]).splitlines()[0] != b"VD104":
        raise RuntimeError("Use the private VD104 emulator only")
    qemu = "/data/local/tmp/qemu-arm64"
    cart = "run-as org.vanilladeluxe.campaign cat files/vd-checks/fixture.nds"
    digest = sp.check_output(adb+["shell", cart+" | sha1sum"]).split()[0]
    if digest != b"a22713711b5cd58dfbafc9688dadea66c59888ce":
        raise RuntimeError("Missing private verification fixture")
    remote = "/data/local/tmp/vd104-"+path.name+"-"+platform
    sp.run(adb+["push", path, remote], check=True)
    sp.run(adb+["shell", "chmod", "755", remote], check=True)
    return adb+["shell", "-T", f"ulimit -c 0; {cart} | nice -n 18 {qemu} {remote}"]


def run(platform, rom, runs, build_only):
    folder = WORK/platform
    folder.mkdir(parents=True, exist_ok=True)
    intel = platform == "mac-x64"
    check = folder/"check"
    if intel:
        intel_build(folder, "course_test.c", "suite")
        if runs:
            intel_build(folder, "tape.c", "tape")
    else:
        arm_build(folder, platform)
        if platform == "android-arm64":
            check = base/platform/"check-arm64"
    if build_only:
        return
    TESTS.mkdir(parents=True, exist_ok=True)
    if intel:
        data = rom.read_bytes()
        if hashlib.sha1(data).hexdigest() != "a22713711b5cd58dfbafc9688dadea66c59888ce":
            raise ValueError("Use the USA verification cartridge")
        smoke = WSL+[rel(check)]
        suite = WSL+[rel(folder/"suite")]
    else:
        data = None
        smoke = guest_cmd(check, platform)
        suite = guest_cmd(folder/"suite", platform)
    output = sp.run(smoke+["/dev/stdin"], input=data, capture_output=True, check=True, timeout=1200)
    if hashlib.sha256(output.stdout).hexdigest() != FIRST or b"PASS 800 steps" not in output.stderr:
        raise RuntimeError("800-step verification failed")
    (TESTS/(platform+"-probe.txt")).write_bytes(output.stderr+b"\n"+FIRST.encode()+b"\n")
    refs = json.loads((ROOT/"tools/portable/windows-courses.json").read_text())
    rows = []
    with sp.Popen(suite, stdin=sp.PIPE if intel else sp.DEVNULL, stdout=sp.PIPE) as child:
        if intel:
            child.stdin.write(data)
            child.stdin.close()
        for row in refs:
            if not intel and row["index"]:
                continue
            w, n, frames, state = child.stdout.readline().split(b" ", 3)
            state = json.loads(state)
            pixels = child.stdout.read(256*384*4)
            digest = hashlib.sha256(pixels).hexdigest()
            assert (int(w), int(n), int(frames), digest) == tuple(
                row[k] for k in ("world", "index", "samples", "video")), row
            assert state["kind"] == 3 and len(state["players"]) == 1
            assert (state["turn"], state["time"], state["players"][0]["x"],
                    state["players"][0]["y"]) == (row["turn"], row["time"], row["x"], row["y"])
            rows.append({"world": int(w), "index": int(n), "samples": int(frames),
                         "video": digest, "pass": True})
            print(platform, len(rows), "matched", flush=True)
        if child.wait(timeout=60) != 0 or len(rows) != (86 if intel else 8):
            raise RuntimeError("Course checks incomplete")
    results = dict(platform=platform, os_runtime=False, selective_render=not intel, courses=rows)
    (TESTS/(platform+"-courses.json")).write_text(json.dumps(results, indent=2)+"\n", newline="\n")
    if intel and runs:
        sp.run(WSL+[rel(folder/"tape")], input=payload(rom, runs), check=True, timeout=5400)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("platforms", nargs="+", choices=(*PLATFORMS, "android-arm64"))
    parser.add_argument("--rom", type=Path, help="USA file for Intel game tests")
    parser.add_argument("--runs", type=Path, help="Optional local Intel replay references")
    parser.add_argument("--build-only", action="store_true")
    args = parser.parse_args()
    if "mac-x64" in args.platforms and not args.rom and not args.build_only:
        parser.error("Intel game tests require --rom")
    for target in args.platforms:
        run(target, args.rom, args.runs, args.build_only)
