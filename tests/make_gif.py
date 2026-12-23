"""python3 tests/make_gif.py spiel.bin spiel.map ziel.gif : kurzes Spiel des Bots"""
import os, sys, random
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from emu import *
e = Emu(sys.argv[1], sys.argv[2], 632, 417, False); e.slept = 77; e.bios(); e.draw(); F = []; r = random.Random(3); off = 0
def st(n):
    global off
    for _ in range(n):
        q = [e.sw('balls', k) for k in (0, 2)]
        if e.b('mode') == 2:
            if e.w('clk') % 23 == 0: off = r.uniform(-1, 1)
            e.mouse(int(q[0]/16+off*e.w('pw')*.4))
        e.step()
        if e.w('clk') % 3 == 0: F.append(e.img.copy())
st(80); e.key(32); st(65); e.key(32); st(420)
p = Image.new('P', (1, 1)); p.putpalette(sum(PAL, ()) + (0, 0, 0)*240)
F = [f.quantize(palette=p, dither=0) for f in F]
F[0].save(sys.argv[3], save_all=True, append_images=F[1:], duration=83, loop=0, optimize=False)
print(len(F), 'Bilder'); F[-1].convert('RGB').save('out/letztes.png')
