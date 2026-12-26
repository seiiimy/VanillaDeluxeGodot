"""Exercise the opening of every campaign course, including towers and cannons."""
from pathlib import Path
from concurrent.futures import ThreadPoolExecutor
import json
import os
import re
import sys
import subprocess

here=Path(__file__).resolve().parent
out=here.parent/"build/portable"/("arm-codegen" if os.getenv("VD_ARM")=="1" else "full104")/"sweep"
out.mkdir(exist_ok=True)
table=(here.parent/"game/src/main/course_table.cpp").read_text()
counts = [int(n) for n in re.search(r'gSubgroupCounts\[12\] = \{([^}]+)',table)[1].split(',')][:8]
jobs = [(w+1,n) for w,total in enumerate(counts) for n in range(total)]
rom=Path(sys.argv[1]).resolve()


def check(job):
    world,index=job
    name=f"{world}-{index:02}"
    try:
        result=subprocess.run(["node","--experimental-wasm-jspi",here/"run.mjs",rom,"760",str(world),str(index)],
                 capture_output=True,text=True,timeout=50,env=dict(os.environ,SWEEP="1"))
        (out/f"{name}.log").write_text(result.stdout+result.stderr)
        if result.returncode:
            raise ValueError(result.stderr[:160])
        frames,samples,course,digest,raw=result.stdout.strip().splitlines()[-1].split(" ",4)
        info=json.loads(raw)
        if course!=f"{world-1},{index}" or not info.get('players') or info['kind']!=3:
            raise ValueError(f"course {course} scene {info['kind']} players {len(info.get('players',[]))}")
        print(name,"ok",flush=True)
        return dict(world=world,index=index,screen=digest,samples=int(samples),turn=info["turn"],x=info["players"][0]["x"])
    except Exception as exc:
        print(name,str(exc),flush=True)
        return dict(world=world,index=index,error=str(exc))


with ThreadPoolExecutor(max_workers=2) as pool:
    data=list(pool.map(check,jobs))
(out/"report.json").write_text(json.dumps(data,indent=2))
failed=[r for r in data if "error" in r]
print("Course openings",len(data)-len(failed),"of",len(data))
sys.exit(bool(failed))
