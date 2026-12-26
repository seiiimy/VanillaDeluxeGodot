"""Build the verification table from the Windows reference executable and the two portable sweeps."""
import argparse
import hashlib
import json
import re
import subprocess
from pathlib import Path
from concurrent.futures import ThreadPoolExecutor

ROOT=Path(__file__).resolve().parents[1]
BUILD=ROOT/"build/portable"
OUT=BUILD/"verification"
def run():
    p=argparse.ArgumentParser()
    p.add_argument("exe",type=Path)
    p.add_argument("rom",type=Path)
    p.add_argument("-j",type=int,default=2)
    a=p.parse_args()
    OUT.mkdir(parents=True,exist_ok=True)
    game=(ROOT/"game/src/main/course_table.cpp").read_text()
    counts=list(map(int,re.search(r"gSubgroupCounts\[12\] = \{([^}]+)",game)[1].split(",")))[:8]
    jobs=[(i+1,j) for i,n in enumerate(counts) for j in range(n)]
    assert len(jobs)==86
    pad=OUT/"input.txt"
    pad.write_text("130 140 A\n200 211 A\n300 875 RIGHT\n365 385 A\n700 727 A\n")
    def sweep(folder):
        data=json.loads((BUILD/folder/"sweep/report.json").read_text())
        assert len(data)==len(jobs) and all("error" not in r for r in data)
        return {(r["world"],r["index"]): r for r in data}
    pc,arm=sweep("full104"),sweep("arm-codegen")
    def check(pair):
        world,course=pair
        dest=OUT/f"{world}-{course}.bmp"
        args=[a.exe,a.rom,"--map","0","0","1","--no-align","--input",pad,"--frames","760","--shot","759",dest]
        if pair!=(1,0):
            args.extend(("--level",str(world-1),str(course),"0"))
        ref=subprocess.run(args,capture_output=True,text=True,timeout=120,check=True)
        state=json.loads((ref.stderr+ref.stdout).split(" ms each, state ")[1].splitlines()[0])
        rgba=bytearray(dest.read_bytes()[54:])
        assert len(rgba)==256*384*4
        rgba[0::4],rgba[2::4]=rgba[2::4],rgba[0::4]
        half=len(rgba)//2
        video=hashlib.sha256(rgba).hexdigest()
        swap=hashlib.sha256(rgba[half:]+rgba[:half]).hexdigest()
        row=dict(world=world,index=course,video=video,turn=state["turn"],x=state["players"][0]["x"],y=state["players"][0]["y"],time=state["time"],samples=pc[pair]["samples"])
        for target,results in [("portable",pc),("arm",arm)]:
            test=results[pair]
            if test["screen"] not in (video[:16],swap[:16]) or any(row[k]!=test[k] for k in ("turn","x","samples")):
                row[target+"_diff"]=test
        print(world,course,"matched" if len(row)==8 else "mismatch",flush=True)
        return row
    with ThreadPoolExecutor(max_workers=a.j) as pool:
        data=list(pool.map(check,jobs))
    (OUT/"windows.json").write_text(json.dumps(data,indent=2)+"\n")
    misses=[r for r in data if len(r)!=8]
    print('Windows reference',len(data)-len(misses),'matched of',len(data))
    if misses: raise SystemExit(1)

if __name__=="__main__":
    run()
