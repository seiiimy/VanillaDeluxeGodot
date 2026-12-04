s32=lambda v: v-(1<<32) if v&0x80000000 else v
R=[[int(x,16) for x in l.split()[1:]] for l in open('/home/claude/test/k3_all.txt')]
C=[s32(int(l.split()[1],16))/4096 for l in open('/home/claude/test/k3_cam.txt')]
mx=(0x21b6a3c-0x21b4c00)//4
P=[l.split() for l in open('/home/claude/test/port_xy.txt')]
bad=[i for i in range(1,min(len(P),len(R))) if abs(float(P[i][1])-s32(R[i][mx])/4096)>0.1 or abs(float(P[i][2])-(-s32(R[i][mx+1])/4096))>0.3]
print('mario diff frames', [b+1 for b in bad[:8]], len(bad), 'of', min(len(P),len(R)))
cb=[(i+1,C[i],P[i][7]) for i in range(1,min(len(P),len(C))) if abs(C[i]-float(P[i][7]))>1.01]
print('cam >1px', len(cb), cb[:3], cb[-3:])
S=[int(l.split()[1],16) for l in open('/home/claude/test/k3_score.txt')]
n=min(len(P),len(S))
print('orig',[(i+1,S[i]) for i in range(1,n) if S[i]!=S[i-1]][-5:]); print('port',[(i+1,int(P[i][4])) for i in range(1,n) if P[i][4]!=P[i-1][4]][-5:])
