"""Compare 2,400 consecutive simulation steps per course with the untouched Win32 release."""
import argparse
import csv
import ctypes as c
import hashlib
import json
from pathlib import Path
import subprocess as sp
from native import base, tool, wabt

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("reference", type=Path)
parser.add_argument("rom", type=Path)
parser.add_argument("--world", type=int, choices=range(1,9))
parser.add_argument("--index", type=int)
parser.add_argument("--lane", type=int, default=0)
parser.add_argument("--lanes", type=int, default=1)
args = parser.parse_args()
assert 0 <= args.lane < args.lanes
dest = base.parent / "extended" / str(args.lane)
dest.mkdir(exist_ok=True, parents=True)
rom = args.rom.read_bytes()
assert hashlib.sha1(rom).hexdigest() == "a22713711b5cd58dfbafc9688dadea66c59888ce"
moves = [(130,140,"A"), (200,211,"A"), (300,2399,"RIGHT"), (610,2399,"X"), (365,385,"A")]
moves += [(frame,frame+26,"A") for frame in range(680,2350,55)]
inputs = dest/"moves.txt"
inputs.write_text("".join(f"{a} {b} {key}\n" for a,b,key in sorted(moves)))
pads = [0]*2400
for a,b,key in moves:
    for i in range(a,b+1):
        pads[i] |= {"RIGHT":16, "A":1, "X":1024}[key]

work = base/"windows"
shim = dest/"steps.c"
shim.write_text('#include "vd.h"\nvoid skip(w2c_vd *v) {w2c_vd_memory(v)->data[*w2c_vd_hw_no_draw(v)]=1;}\n')
ptr, num, string = c.c_void_p, c.c_int, c.c_char_p
abi = {"console_new":(ptr,), "console_boot":(num,ptr,ptr,num,ptr,num),
       "console_start":(num,ptr,num,num,num), "console_check_course":(num,ptr,num,num),
       "console_step":(num,ptr,num,num,num), "console_state":(string,ptr),
       "console_destroy":(None,ptr), "skip":(None,ptr)}
dll = dest/"steps.dll"
sp.run([tool("clang"),"-O2","-fuse-ld=lld","-shared","-I"+str(base/"native"),"-I"+str(wabt/"include"),
        "-DWASM_RT_USE_MMAP=0","-DWASM_RT_MEMCHECK_BOUNDS_CHECK=1","-DWASM_RT_STACK_DEPTH_COUNT=1",
        shim,work/"console.o",*work.glob("vd_*.o"),*work.glob("wasm*.o"),
        *["-Wl,/export:"+n for n in abi],"-o",dll],check=True)
lib = c.CDLL(str(dll))
for name,(ret,*params) in abi.items():
    f = getattr(lib,name)
    f.restype, f.argtypes = ret, params

def trial(world, course):
    trace = dest/"reference.csv"
    cmd = [args.reference,args.rom,"--map","0","0","1","--no-align","--input",inputs,
           "--frames","2400","--no-draw","--trace",trace]
    if (world,course)!=(1,0):
        cmd += ["--level",str(world-1),str(course),"0"]
    sp.run(cmd, capture_output=True, timeout=180, creationflags=0x08004000, check=True)
    g = lib.console_new()
    try:
        assert lib.console_boot(g,rom,len(rom),None,0) and lib.console_start(g,0,0,1)
        assert lib.console_check_course(g,world-1,course)
        level = 0
        with trace.open(newline="") as f:
            rows = csv.DictReader(f)
            for i, pad in enumerate(pads):
                lib.skip(g)
                assert lib.console_step(g,pad,-1,-1), (world,course,i)
                state = json.loads(lib.console_state(g))
                ref = next(rows)
                actual = [state[k] for k in ["frame","kind","score","coins","lives","time"]]
                expect = [int(ref[k]) for k in ["vblank","scene_kind","score","coins","lives","time"]]
                if ref["x"]:
                    level += 1
                    player = state["players"][0]
                    expect += [int(ref[k]) for k in ["x","y","power"]]
                    actual += [player[k] for k in ["x","y","power"]]
                if actual != expect:
                    raise ValueError(world,course,i+1,actual,expect)
            assert next(rows,None) is None
        return {"world":world,"index":course,"steps":len(pads),"player_steps":level,
                "lives":state["lives"],"score":state["score"],"pass":True}
    finally:
        lib.console_destroy(g)

jobs = [(w,j) for w,count in enumerate([9,10,10,11,11,12,11,12],1) for j in range(count)]
results = []
for w,j in jobs[args.lane::args.lanes]:
    if (args.world and args.world!=w) or (args.index is not None and args.index!=j):
        continue
    result = trial(w,j)
    print(w,j,result["steps"],"matched",flush=True)
    results.append(result)
    (dest/"matched.json").write_text(json.dumps(results,indent=2)+"\n",newline="\n")
