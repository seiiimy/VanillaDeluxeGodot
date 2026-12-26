"""Link the console, overlay boundaries, renderer, mixer and host imports."""
import argparse
from concurrent.futures import ThreadPoolExecutor
from itertools import groupby
from pathlib import Path
import re
import subprocess
from build import CORE, HERE, OUT, tool

BUILD = OUT.parent / "full104"
SDK = OUT.parent / "sdk" / "wasi-sysroot-35.0+m"
EXPORTS = """__wasm_call_ctors __stack_pointer malloc free hw_boot core_start hw_step hw_frame hw_screen
hw_top_is_main hw_save_get hw_save_set hw_shutdown hw_state_json hw_no_draw hw_fixed_clock
coop_start coop_step coop_hash deluxe_reset core_left wide_wanted wide_frame wide_compose wide_origin
state_check_heaps state_scene state_turn hw_level_override snd_ready snd_mix core_start_minigames
overlay_run_constructors fiber_entry hw_groups hw_group_count hw_low_memory""".split()


def group(name):
    prefix = name.split("_")[0]
    return prefix if prefix.startswith("ov") or prefix == "own" else "main"


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    global BUILD
    parser.add_argument('--arm',action='store_true',help='Use scalar guest math for ARM hardware code')
    parser.add_argument("--objects", type=Path, default=OUT)
    args = parser.parse_args()
    if args.arm:
        BUILD = OUT.parent / "arm-codegen"
    objects = args.objects.resolve()
    BUILD.mkdir(exist_ok=True, parents=True)
    cc, ld = tool("clang++"), tool("wasm-ld")
    flags = ["--target=wasm32-wasip1", "--sysroot=" + str(SDK), "-std=c++17", "-O2", "-fno-exceptions",
             "-fno-rtti", "-fno-threadsafe-statics", "-fno-sized-deallocation", "-msimd128", "-fwrapv"]
    if args.arm:
        # The optimizer packs independent DSP samples and raster operations into
        # Wasm SIMD. On ARM64 this changed the mixer and shaded pixels. Keep
        # explicit scanline SIMD, but preserve the other operations separately.
        flags += ["-fno-slp-vectorize", "-fno-vectorize", "-ffp-contract=off"]
    flags += ["-I" + str(CORE / x) for x in ("hw", "platform", "coop", "deluxe", "portable/simd")]
    sources = [CORE / "hw" / (n + ".cpp") for n in ["gfx2d", "gfx3d", "wide", "snd", "snd_spu"]]
    sources += [HERE / "host.cpp"]
    objlist, table = [], []
    def generated(name, src):
        path = BUILD / (name + ".cpp")
        if not path.exists() or path.read_text() != src:
            path.write_text(src)
        sources.append(path)
        return name + ".o"

    decls = ['#include "platform.h"', 'extern "C" {']
    for name, files in groupby((objects / "objects.rsp").read_text().splitlines(), group):
        def marker(pos):
            code = ['extern "C" {']
            for kind in ("data", "bss"):
                sym = f"hw_{pos}_{kind}_{name}"
                decls.append(f"extern unsigned char {sym}[];")
                init = "1" if kind == "data" else "0"
                code.append(f'__attribute__((used, aligned(32), section(".{kind}"))) unsigned char {sym}[32] = {{{init}}};')
            objlist.append(generated(pos + "_" + name, "\n".join(code + ["}"])))
        marker("begin")
        objlist.extend('"' + (objects / f).as_posix() + '"' for f in files)
        marker("end")
        if name != "own":
            num = -1 if name == "main" else int(name[2:])
            table.append(f"{{{num}, hw_begin_data_{name}, hw_end_data_{name}, hw_begin_bss_{name}, hw_end_bss_{name}, nullptr, nullptr}},")
    generated("groups", "\n".join(decls + ["extern const OverlayGroup hw_groups[] = {", *table,
                "};", f"extern const int hw_group_count = {len(table)};", "}"]))
    includes = list((CORE / "hw").glob("*.inl")) + list((HERE / "simd").glob("*.h")) + list((CORE / "hw").glob("*.h"))
    def compile_one(src):
        obj = BUILD / (src.stem + ".o")
        deps = [src, Path(__file__)] + (includes if src.parent != BUILD else [])
        if not obj.exists() or max(p.stat().st_mtime for p in deps) > obj.stat().st_mtime:
            subprocess.run([cc, *flags, "-c", str(src), "-o", str(obj)], check=True)
        return obj.name
    with ThreadPoolExecutor(max_workers=2) as pool:
        compiled = list(pool.map(compile_one, sources))
    objlist.extend(f for f in compiled if f not in objlist)
    (BUILD / "link.rsp").write_text("\n".join(objlist))
    opts = ["--no-entry", "--global-base=134217728", "-z", "stack-size=2097152", "--initial-memory=268435456",
            "--export-table", "-Map=game.map", *["--export=" + n for n in EXPORTS]]
    subprocess.run([ld, *opts, "@link.rsp", "-L" + str(SDK / "lib/wasm32-wasip1"), "-lc", str(SDK.parent / "libclang_rt-35.0+m/wasm32-unknown-wasip1/libclang_rt.builtins.a"), "-o", "linked.wasm"],
                   cwd=BUILD, check=True)


    from overlays import split
    (BUILD / "init.wasm").write_bytes(split((BUILD / "linked.wasm").read_bytes(), (BUILD / "game.map").read_text()))
    opt = SDK.parent / "binaryen-version_134.a/bin/wasm-opt"
    subprocess.run([str(opt), "init.wasm", "--fpcast-emu", "-g", "-o", "cast.wasm"], cwd=BUILD, check=True)

    from division import lower
    lower(BUILD, SDK.parent / "wabt-1.0.42")

if __name__ == "__main__":
    main()
