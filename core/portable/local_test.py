"""Exercise native Windows multiplayer from existing v1.0.4 session test inputs."""
from pathlib import Path
import ctypes as c
import struct
import subprocess
import json
import hashlib
import sys
from native import base,tool,wabt

work=base/"windows"
shim=work/"local_shim.c"
def symbol(name):
    return int(next(s.split()[0] for s in (base/"game.map").read_text().splitlines() if s.strip().endswith(' '+name)),16)
shim.write_text('''#include "vd.h"
void draw(w2c_vd *v,int yes) { w2c_vd_memory(v)->data[*w2c_vd_hw_no_draw(v)] = !yes; }
u64 digest(w2c_vd *v){return w2c_vd_coop_hash(v);}
int request(w2c_vd *v){return *(unsigned short*)(w2c_vd_memory(v)->data+'''+str(symbol("gRequestedObjectId"))+''');}
''')
dll=work/"local-play-test.dll"
ptr,num,string=c.c_void_p,c.c_int,c.c_char_p
abi={"console_new":(ptr,), "console_destroy":(None,ptr),"console_boot":(num,ptr,ptr,num,ptr,num),
     "console_start":(num,ptr,num,num,num),"console_error":(string,ptr),"console_state":(string,ptr),
     "console_local":(num,ptr,ptr,num,num,num),"console_peer":(ptr,ptr,num),"console_packets":(num,ptr),
     "console_wide":(num,ptr,num),"console_panorama":(num,ptr,ptr,num),
     "console_pads":(num,ptr,ptr,num),"console_image":(None,ptr,ptr),"draw":(None,ptr,num),
     "request":(num,ptr),"digest":(c.c_uint64,ptr)}
subprocess.run([tool("clang"),"-O2","-fuse-ld=lld","-shared","-I"+str(base/"native"),"-I"+str(wabt/"include"),
                "-DWASM_RT_USE_MMAP=0","-DWASM_RT_MEMCHECK_BOUNDS_CHECK=1","-DWASM_RT_STACK_DEPTH_COUNT=1",
                shim,work/"console.o",*work.glob("vd_*.o"),*work.glob("wasm*.o"),
                *["-Wl,/export:"+n for n in abi],"-o",dll],check=True)
lib=c.CDLL(str(dll))
for name,(ret,*params) in abi.items():
    f=getattr(lib,name)
    f.argtypes,f.restype=params,ret
rom=Path(sys.argv[1]).read_bytes()
assert hashlib.sha1(rom).hexdigest()=="a22713711b5cd58dfbafc9688dadea66c59888ce"

def trial(mode,count):
    g=lib.console_new()
    try:
        assert lib.console_boot(g,rom,len(rom),None,0),lib.console_error(g)
        if mode=='coop':
            assert lib.console_start(g,0,2,1)
            assert lib.console_wide(g,1)
            views=[g]
        else:
            assert lib.console_local(g,rom,len(rom),int(mode=='versus'),count),lib.console_error(g)
            views=[lib.console_peer(g,j) for j in range(count)]
        scene=since=0
        started=0
        transitions=[]
        print('START',mode,count,flush=True)
        for n in range(6500):
            buttons=[0]*count
            points=[(-1,-1)]*count
            if mode=='coop':
                buttons[0]=(1 if (130<=n<=140 or 200<=n<=211 or 365<=n<=385 or 700<=n<=727) else 0)|(16 if n>=300 else 0)
                buttons[1]=(16 if n>=330 else 0)|(1 if 470<=n<=495 else 0)
            elif mode=='versus':
                if scene==5 and 60<since<300:
                    if since%30<4: buttons=[(32,128,32,128,32,32,32,0)[(since-60)//30]]*2
                elif since>60 and since%40<4: buttons[0]=1
                if scene==3:buttons=[16,32]
            elif scene==0x14a:
                if since>=60 and (since-60)%40<5:points[0]=(126,142)
            elif scene==0x150:
                if 100<=since<106 or 150<=since<156:points=[(40,24)]*count
                if since>=220 and (since-220)%40<5:points=[(112,48)]*count
            elif scene==0x151:
                if since>=130 and (since-130)%40<5:points=[(105,168)]*count
            elif 0x166<=scene<=0x180:
                if n%12<5:points=[(10+(n+j*79)%231,10+(n+37*j)%173) for j in range(count)]
            elif n%48<6:
                pts=[(128,96),(128,160),(128,120),(-1,-1),(128,60),(200,100),(60,100),(180,160)]
                points=[pts[(n//48+j)%8] for j in range(count)]
            for v in views:lib.draw(v,int(mode=='coop' or started and n-started>95))
            data=b''.join(struct.pack("<Hhh",b,*pt) for b,pt in zip(buttons,points))
            assert lib.console_pads(g,data,len(data)),(n,lib.console_error(g))
            since+=1
            if mode=='minis':
                req=lib.request(g)
                kind=req if req!=0x181 else scene
            else:
                state=json.loads(lib.console_state(g))
                kind=state["kind"]
            if kind!=scene:
                scene=kind
                since=0
                transitions.append([n,scene])
                print(mode,count,n,'scene',scene,'packets',lib.console_packets(g),flush=True)
            if mode=='versus' and n%20==0:
                assert lib.digest(g)==lib.digest(views[1]),("versus desync",n)
            if mode=='coop' and n==799:
                assert scene==3 and len(state['players'])==2,state
                buf=c.create_string_buffer(342*192*4)
                assert lib.console_panorama(g,buf,1000) and len(set(buf.raw))>32
                print('Co-op players',state['players'],'wide',hashlib.sha256(buf.raw).hexdigest(),flush=True)
                break
            if (mode=='versus' and scene==3) or (mode=='minis' and 0x166<=scene<=0x180):
                if not started:started=n
                if n-started>=150:
                    if mode=='minis':assert all(lib.console_packets(v)>0 for v in views)
                    buf=c.create_string_buffer(256*384*4)
                    hashes=[]
                    for v in views:
                        lib.console_image(v,buf)
                        assert len(set(buf.raw))>8
                        hashes.append(hashlib.sha256(buf.raw).hexdigest()[:16])
                    if mode=='versus':assert len(set(hashes))==2
                    print('Frames',hashes,flush=True)
                    break
        else: raise ValueError(mode,count,'No gameplay',transitions[-8:])
        print('PASS',mode,count,n+1,'steps',lib.console_packets(g),'exchanges',flush=True)
    finally:lib.console_destroy(g)
for arg in sys.argv[2:] or ['coop2','versus2','minis2','minis3','minis4']:
    trial(arg[:-1],int(arg[-1]))
