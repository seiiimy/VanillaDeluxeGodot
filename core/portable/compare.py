"""Compare the production Windows CLI and the portable engine on one opening level per world."""
from pathlib import Path
from concurrent.futures import ThreadPoolExecutor
import hashlib
import os
import json
import re
import sys
import subprocess

ROOT = Path(__file__).resolve().parent
OUT = ROOT.parent / "build/portable" / ("arm-codegen" if os.getenv("VD_ARM")=="1" else "full104")
exe, rom = [Path(arg).resolve() for arg in sys.argv[1:]]
(OUT/"pad.txt").write_text("130 140 A\n200 211 A\n300 875 RIGHT\n365 385 A\n700 727 A\n")


def sha(p):
    return hashlib.sha256(p).hexdigest()[:16]


def check(world):
    dest = OUT/f"world{world}.bmp"
    args = [exe,rom,"--map","0","0","1","--no-align","--input",OUT/"pad.txt","--frames","800","--shot","799",dest]
    if world != 1:
        args.extend(["--level",str(world-1),"0","0"])
    ref = subprocess.run(args,capture_output=True,text=True,check=True,timeout=90)
    expected = json.loads((ref.stderr+ref.stdout).split(" ms each, state ")[1].splitlines()[0])
    result = subprocess.run(["node","--experimental-wasm-jspi",ROOT/"run.mjs",rom,"800",str(world)],
                            capture_output=True,text=True,check=True,timeout=90)
    (OUT / f"world{world}.log").write_text(result.stdout)
    n,samples,course,digest,raw = result.stdout.strip().splitlines()[-1].split(" ",4)
    actual = json.loads(raw)
    px = bytearray(dest.read_bytes()[54:])
    px[0::4],px[2::4] = px[2::4],px[0::4]
    mid = len(px)//2
    diff = {key:[actual.get(key),value] for key,value in expected.items() if value!=actual.get(key)}
    row = dict(world=world,course=course,frame=int(n),samples=int(samples),state_diff=diff,
               video=digest,windows=sha(px),matched=digest in (sha(px),sha(px[mid:]+px[:mid])))
    print(world,course,"state differences",list(diff),"screens",row["matched"],flush=True)
    assert course == str(world-1)+",0" and actual["kind"]==3 and actual["players"] and int(samples)>0
    return row


with ThreadPoolExecutor(max_workers=2) as pool:
    rows = list(pool.map(check,range(1,9)))
(OUT / "parity.json").write_text(json.dumps(rows,indent=2))
sys.exit(any(r["state_diff"] or not r["matched"] for r in rows))
