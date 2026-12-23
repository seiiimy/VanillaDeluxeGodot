#!/bin/bash
cd "$(dirname "$(readlink -f "$0")")"
START_TIME=396.2265625 ./run_full.sh 2300 >/dev/null; echo -n "run1 "; python3 cmp2.py 0.3 2>/dev/null | head -1; python3 -c "
S=[int(l.split()[1],16) for l in open('full_score.txt')]
P=[l.split() for l in open('port_xy.txt')]
n=min(len(S),len(P)); o=[(i,S[i]) for i in range(1,n) if S[i]!=S[i-1]]; p=[(i,int(P[i][4])) for i in range(1,n) if P[i][4]!=P[i-1][4]]
print('run1 scores equal', o==p)"
INP=/home/claude/test/inputs_b2.txt START_TIME=396.2265625 ./run_full.sh 2600 >/dev/null; echo -n "run2 "; OM=/home/claude/test/b2_mario.txt python3 cmp2.py 2.0 2>/dev/null | head -1; python3 -c "
S=[int(l.split()[1],16) for l in open('b2_score.txt')]
P=[l.split() for l in open('port_xy.txt')]
n=min(len(P),2530); o=[(i,S[i]) for i in range(1,n) if S[i]!=S[i-1]]; p=[(i,int(P[i][4])) for i in range(1,n) if P[i][4]!=P[i-1][4]]
print('run2 final', o[-1], p[-1])"
INP=/home/claude/test/inputs_k3.txt ./run_full.sh 1100 >/dev/null; echo "run3"; python3 cmpk3.py | sed -n '1p;3,4p'
INP=/home/claude/test/inputs_p5b.txt START_TIME=396.2265625 ./run_full.sh 1500 >/dev/null; echo "run5"; python3 - <<'PY'
s32=lambda v: v-(1<<32) if v&0x80000000 else v
M=[[int(x,16) for x in l.split()[1:]] for l in open('/home/claude/test/p5_mario.txt')]
P=[l.split() for l in open('/home/claude/test/port_xy.txt')]
bad=[i+1 for i in range(1,min(len(P),len(M))) if abs(float(P[i][1])-s32(M[i][0])/4096)>0.3 or abs(float(P[i][2])+s32(M[i][1])/4096)>0.3]
print('run5 first diff', bad[:3], 'of', len(P))
PY
