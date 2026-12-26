"""Link a stand-alone universal check from the same native macOS objects."""
import subprocess
from native import base, libc, tool, platforms, HERE
from bundle import universal

for target,arch in [("mac-x64","x86_64"),("mac-arm64","arm64")]:
    dest=base/target
    obj=dest/"test.obj"
    subprocess.run([tool("clang"),"-target",platforms[target],
                    "-isystem",libc/"include/any-macos-any","-c",HERE/"native_test.c","-o",obj],check=True)
    subprocess.run([tool("ld64.lld"),"-arch",arch,"-platform_version","macos","11.0","14.0",
                    "-adhoc_codesign",obj,dest/"console.o",*dest.glob("vd_*.o"),*dest.glob("wasm*.o"),
                    libc/"darwin/libSystem.tbd","-o",dest/"native-mac"],check=True)
universal(base,base/"native-mac","native-mac")
