"""Finish native libraries for Godot, retaining platform-specific linkage."""
from pathlib import Path
from subprocess import run
import struct
from build import tool


def link(name, build, objs):
    from native import ndk, libc
    if name == "windows":
        run([tool("clang"), "-fuse-ld=lld", "-shared", *objs, "-o",build/"vd.dll"],check=True)
    elif "android" in name:
        arch = "aarch64" if "arm64" in name else "x86_64"
        lib = ndk / f"sysroot/usr/lib/{arch}-linux-android/24"
        builtins = ndk / f"lib/clang/21/lib/linux/libclang_rt.builtins-{arch}-android.a"
        run([tool("ld.lld"), "-shared","-z","max-page-size=16384","--no-undefined","-soname","libvd.so",
             lib/"crtbegin_so.o", *objs, builtins, "-L"+str(lib),"-lc","-lm","-ldl", lib/"crtend_so.o",
             "-o",build/"libvd.so"],check=True)
    elif "mac" in name:
        arch = "arm64" if "arm64" in name else "x86_64"
        run([tool("ld64.lld"),"-arch",arch,"-platform_version","macos","11.0","14.0",
             "-dylib","-install_name","@rpath/libvd.dylib",*objs,libc/"darwin/libSystem.tbd",
             "-o",build/"libvd.dylib"],check=True)
    else:
        run([tool("llvm-ar"),"--format=darwin","rcs",build/"libvd.a",*objs],check=True)


def universal(folder, out, filename="libvd.dylib"):
    slices = [("mac-x64",0x01000007,3),("mac-arm64",0x0100000c,0)]
    data = bytearray(struct.pack(">II",0xcafebabe,2) + bytes(40))
    for i,(name,cpu,subtype) in enumerate(slices):
        raw = (folder / name / filename).read_bytes()
        if struct.unpack_from("<II",raw) != (0xfeedfacf,cpu):
            raise ValueError("Unexpected Mach-O slice")
        data.extend(bytes(-len(data)%16384))
        struct.pack_into(">IIIII",data,8+i*20,cpu,subtype,len(data),len(raw),14)
        data.extend(raw)
    out.write_bytes(data)
