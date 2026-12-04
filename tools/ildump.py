# Desensamblador IL mínimo (sin paquetes): ildump.py <dll> <Tipo> [filtro de método]
import struct,sys
d=open(sys.argv[1],'rb').read()
pe=struct.unpack_from('<I',d,0x3c)[0]; nsec=struct.unpack_from('<H',d,pe+6)[0]; osz=struct.unpack_from('<H',d,pe+20)[0]
opt=pe+24; magic=struct.unpack_from('<H',d,opt)[0]; dd=opt+(96 if magic==0x10b else 112)
secs=[struct.unpack_from('<8sIIII',d,opt+osz+i*40) for i in range(nsec)]
def off(rva):
  for _,vs,va,rs,ro in secs:
    if va<=rva<va+max(vs,rs): return rva-va+ro
cli=off(struct.unpack_from('<I',d,dd+14*8)[0]); mdr=off(struct.unpack_from('<I',d,cli+8)[0])
vl=struct.unpack_from('<I',d,mdr+12)[0]; p=mdr+16+vl+2; ns=struct.unpack_from('<H',d,p)[0]; p+=2; st={}
for _ in range(ns):
  o,s=struct.unpack_from('<II',d,p); p+=8; e=d.index(b'\0',p); st[d[p:e].decode()]=(mdr+o,s); p=(e+4)&~3
T=st['#~'][0]; hs=d[T+6]; valid=struct.unpack_from('<Q',d,T+8)[0]; p=T+24; rows={}
for i in range(64):
  if valid>>i&1: rows[i]=struct.unpack_from('<I',d,p)[0]; p+=4
R=lambda t:rows.get(t,0)
S=4 if hs&1 else 2; G=4 if hs&2 else 2; B=4 if hs&4 else 2
ix=lambda t:4 if R(t)>=65536 else 2
def cx(ts,bits): return 4 if max(R(t) for t in ts)>=(1<<(16-bits)) else 2
TDR=cx([2,1,0x1b],2)
schema={0:[2,S,G,G,G],1:[cx([0,0x1a,0x23,1],2),S,S],2:[4,S,S,TDR,ix(4),ix(6)],3:[ix(4)],4:[2,S,B],5:[ix(6)],
 6:[4,2,2,S,B,ix(8)],7:[ix(8)],8:[2,2,S],9:[ix(2),TDR],10:[cx([2,1,0x1a,6,0x1b],3),S,B]}
tabs={}
for t in range(11):
  if t not in rows: continue
  sz=schema[t]; out=[]
  for _ in range(rows[t]):
    r=[]
    for k in sz: r.append(struct.unpack_from('<H' if k==2 else '<I',d,p)[0]); p+=k
    out.append(r)
  tabs[t]=out
def s(i):
  o=st['#Strings'][0]+i; return d[o:d.index(b'\0',o)].decode('utf8','replace')
def us(i):
  o=st['#US'][0]+i; n=d[o]; o+=1
  if n&0x80: n=((n&0x3f)<<8)|d[o]; o+=1
  return d[o:o+n-1].decode('utf-16le','replace')
TD=tabs[2]; F=tabs[4]; M=tabs[6]; MR=tabs.get(10,[])
def tname(i):
  return s(TD[i-1][1])
def mowner(mi):  # índice de MethodDef -> tipo
  for k,r in enumerate(TD):
    nxt=TD[k+1][5] if k+1<len(TD) else len(M)+1
    if r[5]<=mi<nxt: return s(r[1])
def fowner(fi):
  for k,r in enumerate(TD):
    nxt=TD[k+1][4] if k+1<len(TD) else len(F)+1
    if r[4]<=fi<nxt: return s(r[1])
def tok(t):
  tb,i=t>>24,t&0xffffff
  if tb==4: return fowner(i)+'.'+s(F[i-1][1])
  if tb==6: return mowner(i)+'::'+s(M[i-1][3])
  if tb==10:
    c=MR[i-1][0]; tag=c&7; ci=c>>3; own={1:lambda:s(tabs[1][ci-1][1]),0:lambda:s(TD[ci-1][1])}.get(tag,lambda:'?')()
    return own+'::'+s(MR[i-1][1])
  if tb==0x70: return repr(us(i))
  if tb==1: return s(tabs[1][i-1][1])
  if tb==2: return tname(i)
  return hex(t)
N1={0x0e:1,0x0f:1,0x10:1,0x11:1,0x12:1,0x13:1,0x1f:1,0x20:4,0x21:8,0x22:4,0x23:8,0x27:4,0x28:4,0x29:4,0x45:-1,0xde:1,0xdd:4,
 0x6f:4,0x70:4,0x71:4,0x72:4,0x73:4,0x74:4,0x75:4,0x79:4,0x7b:4,0x7c:4,0x7d:4,0x7e:4,0x7f:4,0x80:4,0x81:4,0x8c:4,0x8d:4,0x8f:4,0xa3:4,0xa4:4,0xa5:4,0xc2:4,0xc6:4,0xd0:4}
for b in range(0x2b,0x38): N1[b]=1
for b in range(0x38,0x45): N1[b]=4
N2={6:4,7:4,9:2,0xa:2,0xb:2,0xc:2,0xd:2,0xe:2,0x12:1,0x15:4,0x16:4,0x19:1,0x1c:4}
NAMES={0x22:'ldc.r4',0x23:'ldc.r8',0x20:'ldc.i4',0x1f:'ldc.i4.s',0x28:'call',0x6f:'callvirt',0x73:'newobj',0x7b:'ldfld',0x7d:'stfld',0x7e:'ldsfld',0x80:'stsfld',0x72:'ldstr',0x7c:'ldflda'}
def dis(rva):
  o=off(rva); h=d[o]
  if h&3==2: n=h>>2; o+=1
  else: n=struct.unpack_from('<I',d,o+4)[0]; o+=(struct.unpack_from('<H',d,o)[0]>>12)*4
  c=d[o:o+n]; i=0; out=[]
  while i<len(c):
    op=c[i]; i+=1
    if op==0xfe:
      op2=c[i]; i+=1; i+=N2.get(op2,0); continue
    if 0x16<=op<=0x1e: out.append('i%d'%(op-0x16)); continue
    k=N1.get(op,0)
    if k==-1: n2=struct.unpack_from('<I',c,i)[0]; i+=4+4*n2; continue
    a=c[i:i+k]; i+=k
    nm=NAMES.get(op)
    if not nm: continue
    if op==0x22: out.append('%gf'%struct.unpack('<f',a)[0])
    elif op==0x23: out.append('%gd'%struct.unpack('<d',a)[0])
    elif op in(0x20,0x1f): out.append('i%d'%(struct.unpack('<i',a)[0] if k==4 else struct.unpack('<b',a)[0]))
    else: out.append(nm[:2]+':'+tok(struct.unpack('<I',a)[0]).split('.')[-1] if op in(0x7b,0x7d,0x7c,0x7e,0x80) else nm[:2]+':'+tok(struct.unpack('<I',a)[0]))
  return out
want=sys.argv[2]; filt=sys.argv[3] if len(sys.argv)>3 else ''
for k,r in enumerate(TD):
  if s(r[1])!=want: continue
  nxt=TD[k+1][5] if k+1<len(TD) else len(M)+1
  for mi in range(r[5],nxt):
    m=M[mi-1]
    if not m[0]: continue
    ops=dis(m[0]); txt=' '.join(ops)
    if filt and filt.lower() not in (s(m[3])+txt).lower(): continue
    print('==',s(m[3])); print(txt)
if len(sys.argv)>3 and sys.argv[3]=='--fields':
  for k,r in enumerate(TD):
    if s(r[1])!=want: continue
    nxt=TD[k+1][4] if k+1<len(TD) else len(F)+1
    print([s(F[i-1][1]) for i in range(r[4],nxt)])
