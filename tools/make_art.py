#!/usr/bin/env python3
"""Zeichnet alle Bilder von Kullerbunt -> app/art.inc, app/artdef.inc.
Format je Bild: w, h, dann je Zeile: Zahl der Laeufe, Laeufe (oberes Nibble
Farbe, unteres Laenge-1). Farbe 13 = durchsichtig.
Copyright 2026 Johannes Möller, Syhra - Apache License 2.0"""
from pathlib import Path
import math
import numpy as np
from PIL import Image, ImageDraw
PAL = [(0,0,0),(0,0,170),(0,170,0),(0,170,170),(170,0,0),(170,0,170),(170,85,0),(170,170,170),
       (85,85,85),(85,85,255),(85,255,85),(85,255,255),(255,85,85),(255,85,255),(255,255,85),(255,255,255)]
(BLACK,BLUE,GREEN,CYAN,RED,VIOLET,BROWN,LGREY,DGREY,LBLUE,LGREEN,LCYAN,LRED,T,YELLOW,WHITE) = range(16)
OS = 8

# Farbnummern der GEOS-Palette mit Namen, damit die Zeichenroutinen lesbar
# bleiben.
class C:
    """Leinwand in 8facher Groesse; done() waehlt je Pixel die haeufigste Farbe"""
    def __init__(s, w, h):
        s.w, s.h = w, h
        s.im = Image.new('L', (w*OS, h*OS), T); s.d = ImageDraw.Draw(s.im)
    def b(s, b): x0,y0,x1,y1 = [v*OS for v in b]; return [x0,y0,x1-1,y1-1]
    def rect(s, x0,y0,x1,y1,c): s.d.rectangle(s.b((x0,y0,x1,y1)), fill=c)
    def ell(s, x,y,rx,ry,c,o=None,w=1.1):
        if o is not None: s.d.ellipse(s.b((x-rx-w,y-ry-w,x+rx+w,y+ry+w)), fill=o)
        s.d.ellipse(s.b((x-rx,y-ry,x+rx,y+ry)), fill=c)
    def rnd(s, x0,y0,x1,y1,r,c,o=None,w=1.1):
        if o is not None: s.d.rounded_rectangle(s.b((x0-w,y0-w,x1+w,y1+w)), (r+w)*OS, fill=o)
        s.d.rounded_rectangle(s.b((x0,y0,x1,y1)), r*OS, fill=c)
    def poly(s, pts, c, o=None, w=1.1):
        if o is not None:
            q = pts + pts[:2]
            for i in range(0, len(pts), 2): s.line(q[i:i+4], 2*w, o)
        s.d.polygon([v*OS for v in pts], fill=c)
    def line(s, pts, w, c):
        s.d.line([v*OS for v in pts], fill=c, width=max(1, round(w*OS)))
        for i in range(0, len(pts), 2): s.ell(pts[i], pts[i+1], w/2, w/2, c)
    def arc(s, x,y,rx,ry,a0,a1,w,c):
        p = []
        for i in range(13):
            a = math.radians(a0+(a1-a0)*i/12); p += [x+rx*math.cos(a), y+ry*math.sin(a)]
        s.line(p, w, c)
    def done(s, bias=1.3):
        a = np.asarray(s.im).reshape(s.h,OS,s.w,OS).transpose(0,2,1,3).reshape(s.h,s.w,OS*OS)
        n = np.stack([(a==c).sum(2) for c in range(16)],2).astype(float); n[:,:,BLACK] *= bias
        return n.argmax(2)

def ball(f):
    """Kuller, die Kugel: rollt, also dreht sich das Gesicht"""
    c = C(14,14); c.ell(7,7,5.7,5.7,YELLOW,BLACK,1.0)
    a = f*math.pi/4
    def r(x,y): return 7+x*math.cos(a)-y*math.sin(a), 7+x*math.sin(a)+y*math.cos(a)
    for x in (-2.3,2.3): c.ell(*r(x,-1.3),1.0,1.4,BLACK)
    p = []
    for k in range(7):
        t = math.radians(25+130*k/6); p += r(3.2*math.cos(t), .3+3.0*math.sin(t))
    c.line(p, 1.0, RED); return c.done()

def sun():
    c = C(64,64)
    for k in range(12):
        a = k*math.pi/6; b = .16
        c.poly([32+20*math.cos(a-b),32+20*math.sin(a-b),32+30*math.cos(a),32+30*math.sin(a),32+20*math.cos(a+b),32+20*math.sin(a+b)], LRED if k%2 else YELLOW)
    c.ell(32,32,19,19,YELLOW,BROWN,1.2); c.ell(25,25,5,4,WHITE)
    c.ell(25,29,2.2,3.2,BLACK); c.ell(39,29,2.2,3.2,BLACK)
    c.ell(21,37,3.2,2.2,LRED); c.ell(43,37,3.2,2.2,LRED)
    c.arc(32,34,7,7,20,160,1.8,BLACK); return c.done()

def moon():
    c = C(64,64); c.ell(32,32,20,20,YELLOW,BROWN,1.2); c.ell(41,26,17,17,T)
    c.arc(21,34,3,2.4,10,170,1.4,BLACK); c.arc(26,43,3.4,2.4,10,160,1.4,RED); return c.done()

def cloud():
    c = C(72,34); parts = ((16,22,12,9),(30,14,13,12),(47,16,12,11),(58,23,11,8))
    for x,y,a,b in parts: c.ell(x,y,a+1,b+1,LCYAN)
    c.rnd(8,20,66,32,6,LCYAN)
    for x,y,a,b in parts: c.ell(x,y-.6,a-.6,b-.6,WHITE)
    c.rnd(9,19,65,29,5,WHITE)
    c.arc(29,20,2.4,2,190,350,1.3,DGREY); c.arc(42,20,2.4,2,190,350,1.3,DGREY); c.arc(35.5,22,3,2.4,20,160,1.3,DGREY)
    c.ell(25,24,2.2,1.4,LRED); c.ell(46,24,2.2,1.4,LRED); return c.done()

def flower(col, f):
    c = C(18,30); dx = (-1.4,0,1.4,0)[f]
    c.line([9,29,9+dx*.4,20,9+dx,10],1.8,GREEN); c.ell(5.5,24,3.2,1.6,GREEN); c.ell(12.5,22,3.2,1.6,GREEN)
    for k in range(5):
        a = k*2*math.pi/5-math.pi/2; c.ell(9+dx+4.2*math.cos(a),8+4.2*math.sin(a),3.1,3.1,col,BLACK,.7)
    for k in range(5):
        a = k*2*math.pi/5-math.pi/2; c.ell(9+dx+4.2*math.cos(a),8+4.2*math.sin(a),2.9,2.9,col)
    c.ell(9+dx,8,2.9,2.9,YELLOW,BROWN,.6); return c.done()

def fly(f):
    c = C(24,20); w = 8 if f==0 else 3.6
    for s in (-1,1):
        c.ell(12+s*(w*.62+.6),7,w*.62,5,LRED,BLACK,.9); c.ell(12+s*(w*.5+.6),14,w*.5,3.8,YELLOW,BLACK,.9)
        c.ell(12+s*(w*.62+.6),7,w*.25,2,WHITE)
        c.line([12,5,12+s*3,1.4],.9,BLACK)
    c.rnd(11,4,13,17,1,BLACK); return c.done()

def twinkle(n):
    c = C(10,10); r = (2,3.4,5)[n]; q = (.8,1.1,1.4)[n]
    c.poly([5,5-r,5+q,5,5,5+r,5-q,5],WHITE); c.poly([5-r,5,5,5-q,5+r,5,5,5+q],WHITE); c.ell(5,5,1.0,1.0,YELLOW if n else WHITE); return c.done()

def shard(n):
    """Splitter, 9/11/1 werden zur Farbe des Steins"""
    c = C(10,10); a = n*math.pi/4
    q = []
    for k in range(4): q += [5+3.4*math.cos(a+k*math.pi/2), 5+3.4*math.sin(a+k*math.pi/2)]
    c.poly(q, LBLUE, BLUE, .8); c.ell(4.2,4,1,1,LCYAN); return c.done()

def poff(n):
    c = C(40,28); r = (5,9,12.5,14)[n]
    for k in range(8):
        a = k*math.pi/4+.3; x = 20+r*1.2*math.cos(a); y = 14+r*.8*math.sin(a); s = (4,3.4,2.4,1.2)[n]
        if k%2: c.ell(x,y,s,s,WHITE)
        else:
            c.poly([x,y-s*1.2,x+s*.4,y-s*.3,x+s*1.2,y,x+s*.4,y+s*.3,x,y+s*1.2,x-s*.4,y+s*.3,x-s*1.2,y,x-s*.4,y-s*.3],YELLOW)
    return c.done()

def heart(on, w=16):
    c = C(w,w); s = w/16; col,o = (LRED,RED) if on else (BLUE,LBLUE)
    def h(m,cc):
        c.ell(5*s,5.6*s,(3.2+m)*s,(3.2+m)*s,cc); c.ell(11*s,5.6*s,(3.2+m)*s,(3.2+m)*s,cc)
        c.poly([(1.9-m)*s,7*s,(14.1+m)*s,7*s,8*s,(13.4+m*1.3)*s],cc)
    h(1.1,o); h(0,col)
    if on: c.ell(4.6*s,4.8*s,1.3*s,1.1*s,WHITE)
    return c.done()

def bubble(c, col):
    c.ell(13,13,11.4,11.4,col,BLACK,1.1); c.arc(13,13,9,9,195,255,1.6,WHITE)

# Geschenkbilder je Art zeichnen (breites Pad, Mehrfach, Schnecke, Herz,
# Stern).
def item(n):
    c = C(26,26)
    if n == 0:                               # breites Pad
        bubble(c,LGREEN); c.rnd(5,10.5,21,15.5,2.4,LRED,BLACK,.9)
        c.poly([2.6,13,6,9.6,6,16.4],WHITE,BLACK,.5); c.poly([23.4,13,20,9.6,20,16.4],WHITE,BLACK,.5)
    elif n == 1:                             # drei Kugeln
        bubble(c,LBLUE)
        for x,y in ((13,8.4),(8.4,16),(17.6,16)): c.ell(x,y,3.4,3.4,YELLOW,BLACK,.9)
    elif n == 2:                             # Schnecke
        bubble(c,LCYAN); c.rnd(5,17,20,20,1.4,YELLOW,BLACK,.8); c.line([19,18,20.6,12],2,YELLOW)
        c.ell(12,14,5,5,LRED,BLACK,.9); c.arc(12,14,2.6,2.6,0,290,1.2,BLACK); c.ell(20.8,11.4,1,1,BLACK)
    elif n == 3:                             # Herz
        bubble(c,WHITE); a = c.done(); h = heart(1); t = a[5:21,5:21]; t[:] = np.where(h==T,t,h); return a
    else:                                    # Stern
        bubble(c,VIOLET); p = []
        for k in range(10):
            r = 8 if k%2==0 else 3.7; t = k*math.pi/5-math.pi/2; p += [13+r*math.cos(t),13.4+r*math.sin(t)]
        c.poly(p,YELLOW,BLACK,.7)
    return c.done()

# ---- Schriftzug: jeder Buchstabe aus dicken Strichen, einzeln huepfend
LET = {'K':(26,[[4,3,4,33],[21,4,5,19],[10,17,22,33]]), 'u':(24,[[4,13,4,25,7,31,12,33,17,31,20,25],[20,13,20,33]]),
 'l':(12,[[5,2,5,33]]), 'e':(25,[[5,23,20,22,19,16,13,13,7,15,4,22,6,30,13,33,20,30]]),
 'r':(19,[[4,13,4,33],[4,20,9,14,15,14]]), 'b':(24,[[4,2,4,33],[4,19,10,13,17,15,20,23,17,31,10,33,4,28]]),
 'n':(24,[[4,13,4,33],[4,20,9,14,15,14,19,19,20,33]]), 't':(19,[[8,4,8,28,11,33,15,32],[3,13,15,13]])}
def letter(ch, col, lite):
    w, st = LET[ch]; W = (w+9)//2*2; c = C(W,46)
    for g,(d,cc,ww) in enumerate(((2,BLACK,10.5),(0,BLACK,10.5),(0,WHITE,8.4),(0,col,6))):
        for s in st: c.line([v+4+(d if i%2 else 0) for i,v in enumerate(s)], ww, cc)
    for s in st: c.line([v+3+(0 if i%2==0 else 0) for i,v in enumerate(s[:4])], 1.3, lite)
    return c.done(1.0)

def enc(a):
    h,w = a.shape; assert w%2==0 and w<=160; out = [w,h]
    for r in a:
        runs = []; x = 0
        while x < w:
            n = 1
            while x+n < w and r[x+n]==r[x] and n < 16: n += 1
            runs.append(int(r[x])<<4 | n-1); x += n
        while runs and runs[-1]>>4 == T: runs.pop()
        out += [len(runs)]+runs
    return out

WORD = 'Kullerbunt'
COLS = [(LRED,YELLOW),(YELLOW,WHITE),(LGREEN,WHITE),(LCYAN,WHITE),(LBLUE,LCYAN)]
# Alle Bilder in der Reihenfolge der SP_-Nummern erzeugen und als
# art.inc/artdef.inc schreiben.
def sprites():
    S = {}
    for f in range(8): S['BALL%d'%f] = ball(f)
    S['SUN'] = sun(); S['MOON'] = moon(); S['CLOUD'] = cloud()
    for i,col in enumerate((LRED,WHITE,LBLUE)):
        for f in range(3): S['FL%d%d'%(i,f)] = flower(col,f)
    for f in range(2): S['FLY%d'%f] = fly(f)
    for f in range(3): S['TWK%d'%f] = twinkle(f)
    for f in range(2): S['SH%d'%f] = shard(f)
    for f in range(4): S['POF%d'%f] = poff(f)
    S['HRT0'] = heart(0); S['HRT1'] = heart(1)
    for f in range(5): S['IT%d'%f] = item(f)
    for i,ch in enumerate(WORD): S['L%d'%i] = letter(ch,*COLS[i%5])
    return S
def rgb(a): return Image.fromarray(np.array(PAL,dtype=np.uint8)[a])
# Bilder erzeugen und eine Vorschau schreiben, damit man das Ergebnis ohne
# GeoWorks ansehen kann.
def main():
    root = Path(__file__).resolve().parent.parent; S = sprites(); d = ['; erzeugt von tools/make_art.py']; o = d[:]; size = 0
    for i,n in enumerate(S): d.append('%%define SP_%s %d'%(n,i))
    o.append('sprtab:'); o.extend(' dw s_%s'%n for n in S)
    for n,a in S.items():
        e = enc(a); size += len(e); o.append('s_%s:'%n)
        for i in range(0,len(e),24): o.append(' db '+','.join(map(str,e[i:i+24])))
    x = 0; o.append('logox:')                # x jedes Buchstabens im Schriftzug
    for i in range(len(WORD)): o.append(' dw %d'%x); x += S['L%d'%i].shape[1]-7
    d.append('%%define LOGOW %d'%(x+7)); d.append('%%define NLOGO %d'%len(WORD))
    (root/'app/artdef.inc').write_text('\n'.join(d)+'\n'); (root/'app/art.inc').write_text('\n'.join(o)+'\n')
    print('Bilder: %d Bytes'%size)
    sheet = np.full((300,600),3); x=y=m=0
    for a in S.values():
        h,w = a.shape
        if x+w > 600: x=0; y+=m+2; m=0
        t = sheet[y:y+h,x:x+w]; t[:] = np.where(a==T,t,a); x+=w+4; m=max(m,h)
    (root/'out').mkdir(exist_ok=True); rgb(sheet).resize((1200,600),0).save(root/'out/bilder.png')
if __name__ == '__main__': main()
