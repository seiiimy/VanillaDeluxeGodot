"""Replay a complete single-player campaign against the native Windows objects."""
import ctypes as c
import hashlib
import json
from pathlib import Path
import re
import subprocess
import sys
from native import base, tool, wabt

src = base / "native"

work = base / "windows"
rom, keys, reference, save = map(Path,sys.argv[1:])
cartridge = rom.read_bytes()
assert hashlib.sha1(cartridge).hexdigest() == "a22713711b5cd58dfbafc9688dadea66c59888ce"
text = keys.read_text()
total = int(re.search(r"\bsteps (\d+)",text)[1])
inputs = {int(n):(int(p,16),int(x),int(y)) for n,p,_,x,y in
          (s.split() for s in text.splitlines() if s and not s.startswith("#"))}
checks = {row[0]:row for row in [list(map(int,l.split())) for l in reference.read_text().splitlines() if l]}
# Console's first field is the wasm2c instance. Suppress the rasterizer for
# this long run, leaving the shipped objects, thread switching and mixer intact.
shim = work / "replay.c"
shim.write_text('''#include "vd.h"
void skip_raster(w2c_vd *v) { w2c_vd_memory(v)->data[*w2c_vd_hw_no_draw(v)] = 1; }
''')
dll = work / ("replay-" + hashlib.sha256((base / "game.wasm").read_bytes()).hexdigest()[:12] + ".dll")
names = ["console_"+s for s in "new destroy boot start step state error save".split()]+["skip_raster"]
subprocess.run([tool("clang"), "-O2", "-fuse-ld=lld", "-shared", "-I"+str(src), "-I"+str(wabt/"include"),
                "-DWASM_RT_USE_MMAP=0","-DWASM_RT_MEMCHECK_BOUNDS_CHECK=1","-DWASM_RT_STACK_DEPTH_COUNT=1",
                shim, work/"console.o", *work.glob("vd_*.o"), *work.glob("wasm*.o"),
                *["-Wl,/export:"+n for n in names], "-o",dll],check=True)
lib = c.CDLL(str(dll))
ptr, num, string = c.c_void_p,c.c_int,c.c_char_p
for name, (ret, *params) in zip(names,[(ptr,), (None,ptr), (num,ptr,ptr,num,ptr,num),
        (num,ptr,num,num,num), (num,ptr,num,num,num), (string,ptr), (string,ptr), (None,ptr,ptr), (None,ptr)]):
    f = getattr(lib,name)
    f.argtypes, f.restype = params,ret
game = lib.console_new()
try:
    if not lib.console_boot(game,cartridge,len(cartridge),None,0) or not lib.console_start(game,0,0,1):
        raise RuntimeError(lib.console_error(game))
    lib.skip_raster(game)
    pad = (0,-1,-1)
    checked = 0
    for i in range(total):
        pad = inputs.get(i,pad)
        if not lib.console_step(game,*pad):
            raise RuntimeError(i,lib.console_error(game))
        if i+1 in checks:
            info = json.loads(lib.console_state(game))
            player = info["players"][0] if info["players"] else {"x":0,"y":0}
            actual = [i+1,*(info[k] for k in ("kind","turn","world","level","lives","coins","score","time")),
                      player["x"],player["y"]]
            if actual != checks[i+1]:
                raise ValueError("Mismatch",checks[i+1],actual)
            checked += 1
            if not checked%500:
                print(i+1,"world",info["world"]+1,checked,"matched",flush=True)
    data = c.create_string_buffer(8192)
    lib.console_save(game,data)
    if checked != len(checks) or data.raw != save.read_bytes():
        raise ValueError("Final save or checkpoint count differs")
    print("NATIVE REPLAY PASS",total,checked,hashlib.sha256(data.raw).hexdigest(),lib.console_state(game).decode())
finally:
    lib.console_destroy(game)
