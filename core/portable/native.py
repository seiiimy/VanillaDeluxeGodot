"""Build the wasm2c output and the Godot extension with Clang."""
from concurrent.futures import ThreadPoolExecutor
import argparse
from pathlib import Path
import subprocess
import sys
from build import CORE, HERE, OUT, tool

base = OUT.parent / "full104"
sdk = OUT.parent / "sdk"
wabt = sdk / "wabt-1.0.42"
rt = wabt / "share/wabt/wasm2c"
ndk = sdk / "android-ndk-r29/toolchains/llvm/prebuilt/windows-x86_64"
libc = sdk / "zig-x86_64-windows-0.14.1/lib/libc"
platforms = {
    "android-arm64":"aarch64-linux-android24", "android-x64":"x86_64-linux-android24",
    "mac-arm64":"arm64-apple-macos11", "mac-x64":"x86_64-apple-macos11",
    "ios-arm64":"arm64-apple-ios15", "sim-arm64":"arm64-apple-ios15-simulator",
    "windows":"x86_64-pc-windows-msvc",
}


def compile_platform(name, args):
    build = base / name
    arm = name.endswith("-arm64")
    src = base.parent/"arm-codegen/native" if arm else base/"native"
    build.mkdir(exist_ok=True)
    target = platforms[name]
    flags = ["-target", target, "-O2", "-fvisibility=hidden", "-DWASM_RT_USE_MMAP=0",
             "-DWASM_RT_MEMCHECK_BOUNDS_CHECK=1", "-DWASM_RT_STACK_DEPTH_COUNT=1",
             "-fno-strict-aliasing", "-Wno-unused-command-line-argument"]
    if arm:
        flags.append("-ffp-contract=off")
    flags.extend("-I"+str(p) for p in [src, wabt/"include", rt, sdk/"simde", CORE/"ext", HERE])
    if name != "windows":
        flags += ["-fPIC"]
    if "android" in name:
        flags += ["--sysroot=" + str(ndk/"sysroot"), "-D__ANDROID_UNAVAILABLE_SYMBOLS_ARE_WEAK__=0"]
    elif name != "windows":
        flags += ["-isystem", str(libc / "include/any-macos-any")]
    sources = sorted(src.glob("vd_*.c")) + [rt / "wasm-rt-impl.c", rt / "wasm-rt-mem-impl.c"]
    if len(sources) < 3:
        raise RuntimeError("Run wasm2c first")
    if not args.objects:
        sources += [HERE/"console.c", CORE/"ext/gd.cpp", HERE/"bridge.cpp"]

    def compile_one(path):
        out = build / (path.stem + ".o")
        dependencies = [path, src / "vd.h", src / "vd-impl.h"]
        if path.stem in ("console", "bridge"):
            dependencies.append(HERE / "console.h")
        if path.stem=="console":
            dependencies.extend([HERE/"local.inc", CORE/"coop/coop.h", CORE/"hw/wide.h"])
        if path.suffix == ".cpp":
            dependencies.extend((CORE / "ext").glob("*.h"))
        if out.exists() and out.stat().st_mtime_ns > max(dep.stat().st_mtime_ns for dep in dependencies):
            return out
        cmd = [tool("clang"), *flags]
        if path.suffix == ".cpp":
            if "apple" in target:
                cmd += ["-I"+str(HERE/"apple")]
            cmd.extend(["-std=c++17", "-fno-exceptions", "-fno-rtti"])
        cmd.extend(["-c", str(path), "-o", str(out)])
        p = subprocess.run(cmd, capture_output=True)
        (build / (path.stem + ".log")).write_bytes(p.stderr)
        if p.returncode:
            print(name,path.name,p.stderr[:550].decode(errors="replace"),flush=True)
            return None
        print(name, path.name, "OK", flush=True)
        return out
    with ThreadPoolExecutor(max_workers=args.jobs) as pool:
        objs = list(pool.map(compile_one, sources))
    if None in objs:
        return False
    if not args.objects:
        from bundle import link
        link(name, build, objs)
    return True


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("platform", choices=list(platforms), nargs="+")
    parser.add_argument("--objects", action="store_true")
    parser.add_argument("-j","--jobs", type=int, default=5)
    args = parser.parse_args()
    sys.exit(not all([compile_platform(p, args) for p in args.platform]))
