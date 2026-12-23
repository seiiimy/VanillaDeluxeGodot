s32=lambda v: v-(1<<32) if v&0x80000000 else v
M=[[int(x,16) for x in l.split()[1:6]] for l in open('m4_mario.txt')]
S=[int(l.split()[1],16) for l in open('m4_score.txt')]
P=[l.split() for l in open('port_xy.txt')]
n=min(len(P),len(M))
bad=[i for i in range(n) if abs(float(P[i][1])-s32(M[i][0])/4096)>0.3 or abs(float(P[i][2])+s32(M[i][1])/4096)>0.3]
print('n',n,'first mario diffs',bad[:3])
o=[(i,S[i]) for i in range(1,n) if S[i]!=S[i-1]]; p=[(i,int(P[i][4])) for i in range(1,n) if P[i][4]!=P[i-1][4]]
print('scores equal',o==p)
