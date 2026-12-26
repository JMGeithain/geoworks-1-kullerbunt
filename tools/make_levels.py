#!/usr/bin/env python3
"""tools/levels.txt -> app/levels.inc. Je Level: Zahl der Reihen, dann 14 Bytes
je Reihe (0 leer, 1-7 Farbe, 8 Silber, 9 Geschenk)."""
# Level aus der Textdatei levels.txt in Assembler-Daten wandeln: jedes
# Zeichen ist ein Stein, die erste Zeile je Level seine Reihenzahl.
from pathlib import Path
R = Path(__file__).resolve().parent.parent; L = []
for l in (R/'tools/levels.txt').read_text().splitlines():
    if l.startswith('='): L.append((l[2:],[]))
    elif l and l[0] != '#':
        assert len(l) == 14 and set(l) <= set('.1234567SG'), l; L[-1][1].append(l)
o = ['; erzeugt von tools/make_levels.py','levtab:']+[' dw lev%d'%i for i in range(len(L))]
for i,(n,r) in enumerate(L):
    assert 1 <= len(r) <= 9, n; o.append('lev%d: db %d ; %s'%(i,len(r),n))
    for l in r: o.append(' db '+','.join(str('.1234567SG'.index(c)) for c in l))
(R/'app/levdef.inc').write_text('%%define NLEV %d\n'%len(L))
(R/'app/levels.inc').write_text('\n'.join(o)+'\n'); print(len(L),'Level')
