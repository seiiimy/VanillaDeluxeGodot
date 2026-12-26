"""Stream a known campaign to a native test in an isolated emulator or local Linux."""
import argparse
import base64
import hashlib
from pathlib import Path
import re
import struct
import subprocess
from native import HERE, base, ndk, platforms, tool, wabt

def payload(rom, runs):
    data=rom.read_bytes()
    if hashlib.sha1(data).hexdigest()!="a22713711b5cd58dfbafc9688dadea66c59888ce":
        raise ValueError("Use the reference USA game")
    text=(runs/"full.keys").read_text()
    total=int(re.search(r"\bsteps (\d+)",text)[1])
    keys=[(int(n),int(pad,16),int(x),int(y)) for n,pad,_,x,y in
          (l.split() for l in text.splitlines() if l and not l.startswith("#"))]
    ref=[list(map(int,l.split())) for l in (runs/"full.ref").read_text().splitlines() if l]
    save=(runs/"full_p.sav").read_bytes()
    if (total,len(ref),len(save))!=(452836,7547,8192):
        raise ValueError("Reference recording does not match")
    print("Comparing the complete run and save",hashlib.sha256(save).hexdigest(),flush=True)
    return (struct.pack("<III",total,len(keys),len(ref))+
            b"".join(struct.pack("<4i",*row) for row in keys)+
            b"".join(struct.pack("<11i",*row) for row in ref)+save+data)

def android(abi,serial):
    if not re.fullmatch(r"emulator-\d+",serial):
        raise ValueError("Only the dedicated emulator is supported")
    adb=[base.parent/"sdk/platform-tools/adb.exe","-s",serial]
    if subprocess.check_output(adb+["emu","avd","name"]).splitlines()[0]!=b"VD104":
        raise RuntimeError("Not the private VD104 emulator")
    arch="aarch64" if abi=="android-arm64" else "x86_64"
    src=base.parent/"arm-codegen/native" if arch=="aarch64" else base/"native"
    dest=base/abi
    lib=ndk/("sysroot/usr/lib/"+arch+"-linux-android")
    runtime=ndk/("lib/clang/21/lib/linux/libclang_rt.builtins-"+arch+"-android.a")
    obj=dest/"tape.obj"
    subprocess.run([tool("clang"),"-O2","-target",platforms[abi],"--sysroot="+str(ndk/"sysroot"),
                    "-I"+str(src),"-I"+str(wabt/"include"),"-DWASM_RT_USE_MMAP=0",
                    "-DWASM_RT_MEMCHECK_BOUNDS_CHECK=1","-DWASM_RT_STACK_DEPTH_COUNT=1",
                    "-c",HERE/"tape.c","-o",obj],check=True)
    binary=dest/"replay"
    subprocess.run([tool("ld.lld"),"-pie","-dynamic-linker","/system/bin/linker64",lib/"24/crtbegin_dynamic.o",obj,dest/"console.o",
                    *dest.glob("vd_*.o"),*dest.glob("wasm*.o"),runtime, "-L"+str(lib/"24"),"-lc","-lm","-ldl",lib/"24/crtend_android.o",
                    "-o",binary],check=True)
    remote="/data/local/tmp/vd104-"+arch+"-replay"
    subprocess.run(adb+["push",binary,remote],check=True)
    subprocess.run(adb+["shell","chmod","755",remote],check=True)
    package="org.vanilladeluxe.campaign"
    fixture="files/vd-checks/fixture.nds"
    sha=subprocess.check_output(adb+["shell","run-as",package,"sha1sum",fixture]).split()[0]
    if sha!=b"a22713711b5cd58dfbafc9688dadea66c59888ce":
        raise RuntimeError("The isolated app needs the USA verification fixture")
    # Windows adb.exe treats 0x1a as end-of-file on stdin. Carry only the
    # recording and reference in base64, then read the app-private cartridge.
    return adb+["shell","-T",f"(base64 -d && run-as {package} cat {fixture}) | nice -n 18 {remote}"]

def linux():
    out="core/build/portable/full104/linux-x64"
    cmd=["wsl.exe","-d","Ubuntu-24.04","--","nice","-n","17"]
    subprocess.run(cmd+["bash","-c",f"""gcc -O2 -DWASM_RT_USE_MMAP=0 -DWASM_RT_STACK_DEPTH_COUNT=1 \
        -DWASM_RT_MEMCHECK_BOUNDS_CHECK=1 -Icore/build/portable/full104/native \
        -Icore/build/portable/sdk/wabt-1.0.42/include core/portable/tape.c \
        {out}/console.o {out}/vd_*.o {out}/wasm*.o -o {out}/replay -lpthread -lm"""],check=True)
    return cmd+[out+"/replay"]

if __name__=="__main__":
    p=argparse.ArgumentParser()
    p.add_argument("target",choices=["android-x64","android-arm64","linux"])
    p.add_argument("rom",type=Path)
    p.add_argument("runs",type=Path)
    p.add_argument("--serial",default="emulator-5588")
    args=p.parse_args()
    data=payload(args.rom,args.runs)
    cmd=linux() if args.target=="linux" else android(args.target,args.serial)
    print("Native objects:",args.target,flush=True)
    if args.target!="linux":
        data=base64.b64encode(data[:-33554432])+b"\n"
    subprocess.run(cmd,input=data,check=True,timeout=9000)
