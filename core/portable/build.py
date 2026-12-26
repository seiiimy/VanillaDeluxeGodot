"""Compile the freestanding part of the production core with 32-bit pointers.

The resulting relocatable object is the first stage of the build.
See docs/CAMPAIGN_PORT.md for the runtime, native libraries and exports.
"""
import argparse
import concurrent.futures
import importlib.util
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys

HERE = Path(__file__).resolve().parent
CORE = HERE.parent
spec = importlib.util.spec_from_file_location("windows_build", CORE / "build.py")
base = importlib.util.module_from_spec(spec)
spec.loader.exec_module(base)
OUT = CORE / "build" / "portable" / "wasm32"
CPP = ["-x", "c++", "-std=c++98", "-fcheck-new", "-Xclang", "-fno-wchar", "-Xclang", "-mno-constructor-aliases"]
HOST = ["-x", "c++", "-std=c++14", "-fno-sized-deallocation"]


def tool(name):
    p = base.find_clang() / (name + (".exe" if os.name == "nt" else ""))
    if p.is_file():
        return str(p)
    return shutil.which(name) or sys.exit("Missing LLVM tool: " + name)


def sources():
    for group, files in base.read_link_order():
        for name in files:
            path = base.GAME / name
            if name in base.REPLACED:
                continue
            if name.endswith(".s"):
                data = path.with_name(path.stem + "_pc.S")
                if data.exists():
                    yield group, data, None
                continue
            lang = CPP if name.endswith(".cpp") or name in base.AS_CPP else ["-x", "c", "-std=c11"]
            yield group, path, lang + base.FILE_FLAGS.get(name, "").split()
    for folder, mask in (("platform", "sys_*.cpp"), ("coop", "coop_*.cpp"), ("deluxe", "deluxe_*.cpp")):
        for p in sorted((CORE / folder).glob(mask)):
            yield "own", p, HOST


def data_source(src):
    """Translate the single COFF data table to equivalent C relocations."""
    decls, data = [], []
    for line in src.read_text().splitlines():
        line = line.split("//")[0].strip()
        if not line or line.startswith((".section ", ".p2align ", ".globl ")):
            continue
        if re.fullmatch(r"_\w+:", line):
            if data:
                data.append("};")
            data.append("unsigned " + line[1:-1] + "[] = {")
        elif re.fullmatch(r"\.long __ZN\w+", line):
            sym = line.split()[1][1:]
            decls.append("extern void " + sym + "(void);")
            data.append("(unsigned)&" + sym + ",")
        elif re.fullmatch(r"\.long (0x[0-9A-Fa-f]+|\d+)", line):
            data.append(line.split()[1] + ",")
        else:
            raise ValueError("Unrecognized assembly directive: " + line)
    return "\n".join(sorted(set(decls)) + data + ["};", ""])


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("-j", type=int, default=4)
    parser.add_argument("--incremental", action="store_true", help="reuse objects for source-only changes, omit after header or compiler changes")
    args = parser.parse_args()
    OUT.mkdir(parents=True, exist_ok=True)
    cc, ld = tool("clang++"), tool("wasm-ld")
    skip = {"-mno-ms-bitfields", "-mno-stack-arg-probe", "-fno-auto-import", "-gcodeview", "-gline-tables-only"}
    flags = ["--target=wasm32-unknown-unknown", "-O2", "-fshort-wchar"]
    flags += [x for x in base.GAME_FLAGS if x not in skip and not x.startswith("--target=")]
    includes = [HERE / "include"] + [CORE / x for x in ("compat", "hw", "platform", "coop", "deluxe", "game/include")]
    includes += sorted((base.GAME / "libs").rglob("include"))
    flags += ["-I" + str(p) for p in includes] + ["-include", "compat.h"]
    jobs = list(sources())

    def compile_one(job):
        group, path, lang = job
        obj = group + "_" + base.obj_name(path.relative_to(CORE)).split("/")[-1] + ".o"
        if args.incremental and (OUT / obj).exists() and (OUT / obj).stat().st_mtime > path.stat().st_mtime:
            return obj
        # These record diagnostic addresses and profiling timestamps only.
        if path.name in ("kind_overlays.cpp", "sys_checks.cpp"):
            lang = lang + ["-D__builtin_return_address(n)=((void*)0)"]
        if path.name == "sys_wide.cpp":
            lang = lang + ["-D__builtin_ia32_rdtsc()=0ULL"]
        if path.name == "sys_aliases.cpp":
            lang = lang + ["-I" + str(HERE)]
        if lang is None:
            text = data_source(path)
            path = OUT / (path.stem + ".c")
            path.write_text(text)
            lang = ["-x", "c", "-std=c11"]
        p = subprocess.run([cc, *flags, *lang, "-c", str(path), "-o", obj], cwd=OUT, capture_output=True)
        if p.returncode:
            sys.stderr.buffer.write(p.stderr)
            return None
        return obj

    with concurrent.futures.ThreadPoolExecutor(max_workers=args.j) as pool:
        objs = list(pool.map(compile_one, jobs))
    print(f"{len(objs)-objs.count(None)}/{len(objs)} compiled", flush=True)
    if None in objs:
        sys.exit(1)
    (OUT / "objects.rsp").write_text("\n".join(objs))
    subprocess.run([ld, "--fatal-warnings", "-r", "@objects.rsp", "-o", "game.o"], cwd=OUT, check=True)
    print(OUT / "game.o")


if __name__ == "__main__":
    main()
