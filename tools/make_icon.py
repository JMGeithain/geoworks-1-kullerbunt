#!/usr/bin/env python3
"""Zeichnet icon/icon_kullerb.pcx (64 x 40, 8-Bit-PCX): Kuller huepft vom Pad,
darueber drei Steine. Index 0 = durchsichtig, 1..16 = GEOS-Farbe + 1."""
from pathlib import Path
import struct, math
import numpy as np
import make_art as m
W, H = 64, 40; c = m.C(W, H)
for x,col in ((3,m.LRED),(23,m.LGREEN),(43,m.LBLUE)):
    c.rnd(x,2,x+18,12,2,col,m.BLACK,1); c.rect(x+2,3,x+9,4,m.WHITE)
    c.rect(x+4,5,x+8,10,m.WHITE); c.rect(x+10,5,x+14,10,m.WHITE); c.rect(x+6,7,x+8,10,m.BLACK); c.rect(x+12,7,x+14,10,m.BLACK)
c.ell(45,20.5,6,6,m.YELLOW,m.BLACK,1); c.ell(43,19,1,1.4,m.BLACK); c.ell(47.4,19,1,1.4,m.BLACK); c.arc(45,20.5,3.2,3,20,160,1.1,m.RED)
c.rnd(8,30,56,38,3.4,m.YELLOW,m.BLACK,1); c.rnd(8,30,16,38,3.4,m.LRED); c.rnd(48,30,56,38,3.4,m.LRED)
for x in (26,38): c.ell(x,30.5,4,4.4,m.WHITE,m.BLACK,1); c.ell(x+1.4,30,1.6,2,m.BLUE)
a = c.done(1.1); img = np.where(a == m.T, 0, a+1).tolist()
def rle(row):
    out, i = bytearray(), 0
    while i < len(row):
        n = 1
        while i+n < len(row) and row[i+n] == row[i] and n < 63: n += 1
        out += bytes((0xC0|n, row[i])) if n > 1 or row[i] >= 0xC0 else bytes((row[i],)); i += n
    return out
hdr = struct.pack('<BBBBHHHHHH',10,5,1,8,0,0,W-1,H-1,72,72)+b'\0'*48+bytes((0,1))+struct.pack('<HH',W,1)+b'\0'*58
pal = bytearray(768)
for i,rgb in enumerate(m.PAL): pal[3*i+3:3*i+6] = bytes(rgb)
r = Path(__file__).resolve().parent.parent
(r/'icon/icon_kullerb.pcx').write_bytes(hdr+b''.join(rle(x) for x in img)+b'\x0c'+pal)
m.rgb(np.where(a == m.T, 7, a)).resize((512,320),0).save(r/'out/icon.png')
