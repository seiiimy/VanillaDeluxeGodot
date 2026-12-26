"""Build a standalone Android ARM64 test against the actual game objects."""
import argparse
import subprocess
from native import base, ndk, tool, platforms, HERE, wabt
parser=argparse.ArgumentParser()
parser.add_argument("--sample-render",action="store_true",help="Rasterize only selected frames for emulation")
opts=parser.parse_args()
flags=[]
if opts.sample_render:
    flags=["-DVD_SAMPLE_RENDER","-DWASM_RT_USE_MMAP=0","-DWASM_RT_MEMCHECK_BOUNDS_CHECK=1",
           "-DWASM_RT_STACK_DEPTH_COUNT=1","-I"+str(base.parent/"arm-codegen/native"),"-I"+str(wabt/"include")]
dest=base/'android-arm64'
lib=ndk/'sysroot/usr/lib/aarch64-linux-android'
builtins=ndk/'lib/clang/21/lib/linux/libclang_rt.builtins-aarch64-android.a'
obj=dest/'test.obj'
subprocess.run([tool("clang"),*flags,"-target",platforms['android-arm64'],"--sysroot="+str(ndk/'sysroot'),"-c",HERE/"native_test.c","-o",obj],check=True)
subprocess.run([tool("ld.lld"),"-static",lib/"24/crtbegin_static.o",obj,dest/"console.o",*dest.glob("vd_*.o"),*dest.glob('wasm*.o'),"--start-group",lib/'libc.a',lib/'libm.a',lib/'libdl.a',builtins,"--end-group",lib/"24/crtend_android.o","-o",dest/"check-arm64"],check=True)
