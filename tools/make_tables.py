#!/usr/bin/env python3
"""app/tables.inc: Sinus (256 Werte, +-64) und Flugrichtungen vom Pad.
33 Richtungen von -62 bis 62 Grad, Laenge 48 (3 Pixel in 1/16)."""
# Vorberechnete Tabellen erzeugen (Richtungen, Tonhoehen): hier darf
# gerechnet werden, im Spiel selbst nicht.
import math
from pathlib import Path
s = [round(64*math.sin(i*math.pi/128)) for i in range(256)]
o = ['; erzeugt von tools/make_tables.py','sintab:']+[' db '+','.join(map(str,s[i:i+16])) for i in range(0,256,16)]+['dirtab:']
for i in range(33):
    a = math.radians((i-16)*62/16); x = round(48*math.sin(a)); o.append(' dw %d,%d'%(x if x else 2, -round(48*math.cos(a))))
(Path(__file__).resolve().parent.parent/'app/tables.inc').write_text('\n'.join(o)+'\n')
