import sys
s32=lambda v: v-(1<<32) if v&0x80000000 else v
R=[[int(x,16) for x in l.split()[1:]] for l in open('/home/claude/test/k3_all.txt')]
mx=(0x21b6a3c-0x21b4c00)//4; kx=(0x21b4d0c-0x21b4c00)//4
P=[l.split() for l in open('/home/claude/test/port_xy.txt')]
a,b=int(sys.argv[1]),int(sys.argv[2])
for i in range(a,min(b,len(P),len(R))):
    print(i, P[i][1],P[i][2], '|', round(s32(R[i][mx])/4096,3), round(-s32(R[i][mx+1])/4096,3), 'K', s32(R[i][kx])/4096, 'port gx',P[i][3], P[i][4])
