#!/usr/bin/env python3
"""Condense a TRAP ring dump from run.mjs into runs of straight-line code: bank:start-end."""
import sys
txt = sys.stdin.read()
i = txt.find('TRAP')
lines = txt[i:].split('\n')
ent = lines[1].split()
n = int(sys.argv[1]) if len(sys.argv) > 1 else 60
out = []
for e in ent:
    b, a = e.split(':'); a = int(a, 16)
    if out and out[-1][0] == b and 0 < a - out[-1][2] <= 3:
        out[-1][2] = a
    else:
        out.append([b, a, a])
print(lines[0])
toks = ['%s:%04X-%04X' % (b, s, e) for b, s, e in out]
ded = []
for t in toks:
    if ded and ded[-1][0] == t:
        ded[-1][1] += 1
    else:
        ded.append([t, 1])
print(' '.join(t + ('x%d' % c if c > 1 else '') for t, c in ded[-n:]))
