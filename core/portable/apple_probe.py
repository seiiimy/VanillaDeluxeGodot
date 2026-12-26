"""Test only our own cross-compiled Mach-O game instructions with a Linux test host.
Uses the two release game dylibs and the two static iOS libraries. No Apple OS,
engine, SDK, signatures or application startup are exercised here. Test-only.
"""
import argparse
import hashlib
import re
import struct
import subprocess as sp
from native import HERE, base, tool, ndk, libc, wabt

ROOT=HERE.parents[1]
WORK=base.parent/"apple-qa"
ORIGIN=0x8000000
DATA=["console_new","console_boot","console_start","console_step","console_state",
      "console_error","console_save","console_audio","console_image","console_destroy",
      "w2c_vd_hw_no_draw","w2c_vd_memory","console_check_course","console_pads",
      "console_local","console_packets","console_peer","console_wide","console_panorama"]

PLATFORMS=("mac-x64","mac-arm64","ios-arm64","sim-arm64")


def compile_probe(platform):
    if platform not in PLATFORMS: raise ValueError(platform)
    folder=WORK/platform
    folder.mkdir(parents=True,exist_ok=True)
    arch="x86_64" if platform=="mac-x64" else "arm64"
    src=base/platform/"libvd.dylib"
    original=src
    if platform in ["ios-arm64","sim-arm64"]:
        src=folder/"native-probe.dylib"
        original=base/platform/"libvd.a"
        target="ios" if platform=="ios-arm64" else "ios-simulator"
        sp.run([tool("ld64.lld"),"-arch","arm64","-platform_version",target,"15.0","17.0",
                "-dylib","-no_fixup_chains","-u","_vd_init","-undefined","dynamic_lookup",
                "-force_load",original,"-o",src],check=True)
    raw=src.read_bytes()
    def listing(toolname,*args):
        return sp.check_output([tool(toolname),*args,src],text=True).splitlines()
    symbols={line.split()[2][1:]:int(line.split()[0],16) for line in listing("llvm-nm")
             if re.match("^[0-9a-f]+ [tT] _",line)}
    def obj(flag):
        return [line.split() for line in listing("llvm-objdump","--macho",flag)]
    sections={line[1]:(int(line[3],16),int(line[2],16)) for line in obj("--section-headers")
              if len(line)>4 and line[0].isdigit()}
    start=sections["__got"][0]
    last=sections["__thread_bss"][0]
    end=sum(sections["__bss"])
    assert start%4096==0 and start<last<end
    imports={"___stderrp":"vd_stderr","___stack_chk_guard":"vd_guard",
             "__tlv_bootstrap":"vd_tls","___memcpy_chk":"vd_copy","dyld_stub_binder":"abort",
             "___assert_rtn":"abort","___stack_chk_fail":"abort","___bzero":"vd_bzero","_bzero":"vd_bzero",
             "_siglongjmp":"abort","_sigsetjmp":"vd_no_trap"}
    allowed={"abort","bzero","calloc","free","fwrite","malloc","memcpy","memmove",
             "memset","realloc","strlen","snprintf","pthread_create","pthread_exit","pthread_join"}
    # Bind once at link time. The original read-only instructions use the same
    # relative offsets to reach these data slots. There is no runtime loader.
    patches={}
    for row in obj("--bind")+obj("--lazy-bind"):
        if not row or not row[0].startswith("__DATA"): continue
        name=row[-1]
        if name not in imports:
            assert name[1:] in allowed or name.startswith(("_pthread_mutex_","_pthread_cond_","_pthread_attr_")),name
        patches[int(row[2],16)]=imports.get(name,name[1:])
    for row in obj("--rebase"):
        if not row or not row[0].startswith("__DATA"):continue
        assert row[3]=="pointer"
        pos=int(row[2],16)
        delta=struct.unpack_from("<Q",raw,pos)[0]
        assert delta<end
        # An eager binding takes precedence over a lazy stub rebase.
        patches.setdefault(pos,hex(ORIGIN+delta))
    image=folder/"slice.bin"
    image.write_bytes(raw[:last])
    assert len(patches)>1000
    lines=['.section .vdcode,"ax",%progbits',f'.incbin "{image.relative_to(ROOT).as_posix()}",0,{start}',
           '.section .vddata,"aw",%progbits']
    cursor=start
    for offset,value in sorted(patches.items()):
        assert cursor<=offset<last
        if cursor<offset:
            lines.append(f'.incbin "{image.relative_to(ROOT).as_posix()}",{cursor},{offset-cursor}')
        lines.append(".quad "+value)
        cursor=offset+8
    if cursor<last:
        lines.append(f'.incbin "{image.relative_to(ROOT).as_posix()}",{cursor},{last-cursor}')
    lines.append(f".zero {end-last}")
    lines.extend([".text",".global vd_tls","vd_tls:"])
    # Darwin TLV access preserves all registers except the result.
    if arch=="x86_64":
        lines.extend(["movq %fs:0,%rax","leaq vd_slot@tpoff(%rax),%rax","addq 16(%rdi),%rax","ret"])
    else:
        lines.extend(["str x1,[sp,#-16]!","mrs x1,tpidr_el0","add x1,x1,:tprel_hi12:vd_slot",
                      "add x1,x1,:tprel_lo12_nc:vd_slot","ldr x0,[x0,#16]","add x0,x0,x1",
                      "ldr x1,[sp],#16","ret"])
    lines.append('.section .note.GNU-stack,"",%progbits')
    asm=folder/"sections.S"
    asm.write_text("\n".join(lines)+"\n",newline="\n")
    ld=folder/"addresses.ld"
    ld.write_text("\n".join(f"{s} = {hex(ORIGIN+symbols[s])};" for s in DATA)+"\n",newline="\n")
    harness=folder/"sys.c"
    harness.write_text("""#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <pthread.h>
__thread unsigned char vd_slot[4096] __attribute__((aligned(64)));
FILE *vd_stderr;
uintptr_t vd_guard=0x1234123412341234UL;
__attribute__((constructor)) static void init(void){ vd_stderr=stderr; }
void vd_bzero(void *p,size_t n){memset(p,0,n);}
void *vd_copy(void *a,const void *b,size_t n,size_t limit){
    if(n>limit) abort();
    return memcpy(a,b,n);
}
// No recovery in the test harness. All guest traps abort via siglongjmp.
int vd_no_trap(void *p,int mask){return 0;}
""",newline="\n")
    def rel(path):return path.relative_to(ROOT).as_posix()
    binary=folder/"check"
    offsets=["--section-start=.vdcode="+hex(ORIGIN),"--section-start=.vddata="+hex(ORIGIN+start)]
    (folder/"data-offset.txt").write_text(str(start))
    if arch=="x86_64":
        sp.run(["wsl.exe","-d","Ubuntu-24.04","--","nice","-n","16","gcc","-pthread","-O2","-no-pie",
                rel(asm),rel(harness),rel(HERE/"native_test.c"),rel(ld),"-Wl,"+",".join(offsets),"-o",rel(binary)],check=True)
    else:
        lib=ndk/"sysroot/usr/lib/aarch64-linux-android"
        runtime=ndk/"lib/clang/21/lib/linux/libclang_rt.builtins-aarch64-android.a"
        objs=[]
        for path in [asm,harness,HERE/"native_test.c"]:
            objfile=folder/(path.stem+".o")
            sp.run([tool("clang"),"-O2","-target","aarch64-linux-android30","--sysroot="+str(ndk/"sysroot"),
                    "-DVD_SAMPLE_RENDER","-DWASM_RT_USE_MMAP=0","-DWASM_RT_MEMCHECK_BOUNDS_CHECK=1",
                    "-DWASM_RT_STACK_DEPTH_COUNT=1","-I"+str(base.parent/"arm-codegen/native"),
                    "-I"+str(wabt/"include"),"-c",path,"-o",objfile],check=True)
            objs.append(objfile)
        sp.run([tool("ld.lld"),"-static",lib/"24/crtbegin_static.o",*objs,ld,*offsets,
                "--start-group",lib/"libc.a",lib/"libm.a",lib/"libdl.a",runtime,"--end-group",
                lib/"24/crtend_android.o","-o",binary],check=True)
    # Ensure actual linked instructions are present unmodified.
    executable=binary.read_bytes()
    assert raw[:start] in executable
    print(platform,"input",hashlib.sha256(original.read_bytes()).hexdigest(),
          "code",hashlib.sha256(raw[slice(sections["__text"][0],sum(sections["__text"]))]).hexdigest(),
          "read-only",start,flush=True)
    return binary
if __name__=="__main__":
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("platforms", nargs="+", choices=PLATFORMS)
    for platform in parser.parse_args().platforms:
        compile_probe(platform)
