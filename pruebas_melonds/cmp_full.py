s32=lambda v: v-(1<<32) if v&0x80000000 else v
M=[[int(x,16) for x in l.split()[1:]] for l in open('/home/claude/test/full_mario.txt')]
X=[s32(r[0])/4096 for r in M]; Y=[-s32(r[1])/4096 for r in M]; ID=[r[(0x21b7148-0x21b6a3c)//4] for r in M]
S=[int(l.split()[1],16) for l in open('/home/claude/test/full_score.txt')]
P=[l.split() for l in open('/home/claude/test/port_xy.txt')]
first=None
for i in range(len(P)-1):
    px,py=float(P[i][1]),float(P[i][2])
    if (abs(px-X[i])>2 or abs(py-Y[i])>3):
        first=i; break
print('first divergence', first)
if first is not None:
    for i in range(max(0,first-6), min(len(P)-1, first+14)): print(i, round(X[i],2), P[i][1], "|", round(Y[i],2), P[i][2], ID[i], 'st', P[i][6], 'score', S[i], P[i][4])
