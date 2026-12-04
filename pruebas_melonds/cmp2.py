import sys
s32=lambda v: v-(1<<32) if v&0x80000000 else v
M=[[int(x,16) for x in l.split()[1:]] for l in open(__import__('os').environ.get('OM','/home/claude/test/full_mario.txt'))]
X=[s32(r[0])/4096 for r in M]; Y=[-s32(r[1])/4096 for r in M]; VY=[s32(r[(0x21b6a60-0x21b6a3c)//4])/4096 for r in M]; ID=[r[(0x21b7148-0x21b6a3c)//4] for r in M]
P=[l.split() for l in open('/home/claude/test/port_xy.txt')]
tol=float(sys.argv[1]) if len(sys.argv)>1 else 0.3
f=next((i for i in range(1,len(P)) if abs(float(P[i][1])-X[i])>tol or abs(float(P[i][2])-Y[i])>tol), None)
print('first >',tol,':',f)
if f:
    for i in range(f-4,f+10): print(i, round(X[i],3), P[i][1], '|', round(Y[i],3), P[i][2], 'vy', round(VY[i],3), 'id', ID[i], 'st', P[i][6], 'sc', P[i][4])
