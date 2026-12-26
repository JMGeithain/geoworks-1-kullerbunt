"""python3 tests/run_tests.py spiel.bin spiel.map ausgabeordner
Spielt Kullerbunt in einem 8086-Emulator:
 * die Steine warten auf die Fenstergroesse und bauen sich dann vollstaendig auf
 * ein Bot spielt jedes Level zu Ende, in mehreren Fenstergroessen
 * das schrittweise gezeichnete Bild = alles neu gezeichnet
 * Pfeiltasten, Maus, Pause, Verlieren, Rekord, Geschenke, Groesse aendern"""
import os, random, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from emu import *
B, M, O = sys.argv[1:4]; os.makedirs(O, exist_ok=True)
TITLE, READY, PLAY, PAUSE, CLEAR, OVER = range(6); NC = 126
# Emulator mit einer Fenstergroesse starten und das Spiel bis zum Titel
# laufen lassen.
def new(vw, vh, files=None, watch=True, seed=0):
    e = Emu(B, M, vw, vh, watch); e.files = files if files is not None else {}; e.slept = seed; e.bios(); e.draw()
    assert e.b('mode') == TITLE and e.posted == 1 and e.b('running') == 1; return e
def same(e, what):
    a = e.img.copy(); e.newimg(); e.draw()
    if a.tobytes() != e.img.tobytes():
        from PIL import ImageChops
        a.save(O+'/teil.png'); e.img.save(O+'/voll.png'); raise AssertionError((what, ImageChops.difference(a, e.img).getbbox()))
def ball(e, i=0):
    o = i*16; return e.sw('balls', o), e.sw('balls', o+2), e.sw('balls', o+4), e.sw('balls', o+6), e.b('balls', o+8)
# Bot, der das Pad unter die Kugel stellt und so jedes Level zu Ende spielen
# kann.
def bot(e, off):
    """Maus unter die tiefste fallende Kugel"""
    b = [q for q in (ball(e, i) for i in range(6)) if q[4] == 1]
    if b:
        q = max(b, key=lambda q: (q[3] > 0, q[1])); s = e.w('scale'); e.mouse(int((q[0]/16 + off*e.w('pw')*.4)*s))
def hearts(e): e.wb('lives', 5); e.wb('huddirty', e.b('huddirty') | 4)
# Spiel in den Bereit-Zustand bringen: Mauer abwarten, Kugel auf dem Pad.
def ready(e):
    n = 0
    while not e.b('built'): e.step(); n += 1; assert n < 200
    return n
# ---- Aufbau erst bei bekannter Groesse
e = new(632, 417); assert e.w('W') == 632 and e.w('H') == 417
for i in range(6): e.step(); assert not any(e.arr('cgrow', NC)), 'zu frueh'
assert e.msgs == [(0x41c2, 0x24)], e.msgs
e.vw, e.vh = 1016, 701; e.newimg(); e.draw(); assert not any(e.arr('cgrow', NC)); assert e.w('W') == 1016
for i in range(8): e.step(); assert not any(e.arr('cgrow', NC)), 'wartet nicht'
e.step(25); same(e, 'Aufbau'); e.img.save(O+'/aufbau.png'); ready(e)
assert all(g == 6 for g, t in zip(e.arr('cgrow', NC), e.arr('ctype', NC)) if t)
assert e.w('stw')*14 + 2*e.w('gx') >= 1016-13; same(e, 'steht'); e.img.save(O+'/titel.png'); print('Aufbau ok')
# ---- Pfeiltasten: halten, loslassen, Rand
e = new(632, 417); ready(e); e.key(32); assert e.b('mode') == READY; ready(e)
x = e.w('px'); e.key(0x92, 0xff); e.step(10); assert e.w('px') > x+40; e.key(0x92, 0xff, up=True); e.step(); x = e.w('px'); e.step(5); assert e.w('px') == x
e.key(0x93, 0xff); e.step(20)
for _ in range(5): e.key(0x93, 0xff); e.step(10)
assert e.w('px') == 0; same(e, 'links'); e.step(60); assert e.b('keydir') == 0
for _ in range(10): e.key(0x92, 0xff); e.step(10)
assert e.w('px') == 632-e.w('pw'); same(e, 'rechts')
for mx in (0, 631, 300): e.mouse(mx); e.step(30); same(e, ('Maus', mx))
assert abs(e.w('px')+e.w('pw')//2-300) < 2; print('Pad ok')
# ---- Pause
e.key(32); assert e.b('mode') == PLAY; e.step(10); e.key(ord('p')); assert e.b('mode') == PAUSE; b = ball(e); e.tick(30); assert ball(e) == b
e.img.save(O+'/pause.png'); same(e, 'Pause'); e.key(ord('p')); e.step(3); assert e.b('mode') == PLAY and ball(e) != b; same(e, 'weiter')
# ---- alle Leben verlieren, Rekord
e.ww('score', 1234); e.mouse(5)
for k in range(3):
    assert e.b('lives') == 3-k; n = 0
    if e.b('mode') == READY: e.key(32)
    while e.b('mode') == PLAY:
        q = ball(e); e.mouse(0 if q[0] > 316*16 else 631); e.step(); n += 1; assert n < 6000
        if n % 400 == 399: e.wb('widet', 0); [e.wb('balls', 0, i*16+8) for i in range(1, 6)]
assert e.b('mode') == OVER and e.b('newrec') == 1; e.step(20); same(e, 'vorbei'); e.img.save(O+'/vorbei.png')
rec = e.w('record'); assert rec >= 1234 and e.files['KULLERB.SAV'][4:6] == rec.to_bytes(2, 'little')
e.step(20); e.click(200, 200); assert e.b('mode') == READY and e.w('score') == 0 and e.b('lives') == 3
f = new(632, 417, e.files); assert f.w('record') == rec; print('Leben, Rekord ok')
# ---- jedes Level mit dem Bot
rnd = random.Random(4); got = set(); mx = 0
sizes = [(632, 417), (790, 540), (1016, 701), (1272, 960), (632, 340), (420, 300), (1911, 1010), (301, 211)]
for lv in (range(12) if len(sys.argv) < 5 else map(int, sys.argv[4].split(','))):
    vw, vh = sizes[lv % len(sizes)]; e = new(vw, vh, watch=lv % 3 == 0, seed=lv*999); ready(e); e.ww('level', lv); e.wb('round', min(lv, 8)); e.call('start_level', far=False); ready(e)
    hearts(e); e.step(); n = 0; off = 0; drops = 0; same(e, ('Level', lv)); e.img.save(O+'/level%02d.png' % (lv+1))
    while e.b('mode') in (READY, PLAY):
        if e.b('mode') == READY: e.key(32); drops += 1; hearts(e)
        if n % 23 == 0: off = rnd.uniform(-1, 1)
        bot(e, off); d = e.ndraw; n += 1
        if n % 12 < 3 or n % 97 == 0: e.step(); mx = max(mx, e.ndraw-d)
        else: e.call('step', far=False)   # nur rechnen, nicht zeichnen
        assert n < 60000, (lv, 'Endlos')
        for i in range(6):
            q = ball(e, i)
            if q[4] == 1: assert 6*16 <= q[0] <= e.w('xmax') and q[1] >= 28*16 and abs(q[3]) >= 20, q
        for t in e.arr('slots', 54*32)[44*32::32][:5]: got.add(t)
        if n % 97 == 0: same(e, (lv, n))
        if n == 200: e.img.save(O+'/spiel%02d.png' % (lv+1))
        if n == 300 and lv % 2:       # mitten im Spiel ein anderes Fenster
            k = sum(map(bool, e.arr('ctype', NC))); e.vw, e.vh = sizes[(lv+3) % len(sizes)]; e.newimg(); e.draw(); assert e.b('built') == 0
            b = ball(e); e.step(5); assert ball(e) == b or b[4] != 1; ready(e); assert k-3 <= sum(map(bool, e.arr('ctype', NC))) <= k; same(e, 'Groesse')
    assert e.b('mode') == CLEAR and not any(e.arr('ctype', NC)); e.step(80); same(e, 'geschafft'); e.img.save(O+'/fertig.png'); e.click(9, 60); assert e.w('level') == lv+1 and e.b('mode') == READY
    print('Level %2d  %4dx%-4d %5.0f s Spielzeit, %d Baelle, %d Punkte' % (lv+1, vw, vh, n/36, drops, e.w('score')))
print('hoechstens %d Teilbilder je Schritt' % mx)
for t in (0, 1, 2, 3, 4):                 # jedes Geschenk einzeln
    e = new(632, 417); ready(e); e.key(32); ready(e); e.key(32); e.step(4); l = e.b('lives'); s = e.w('score')
    e.call(('it_wide', 'it_multi', 'it_snail', 'it_heart', 'it_star')[t], far=False); e.step(20)
    assert [e.w('widet') > 0 and e.w('pw') > 90, sum(ball(e, i)[4] == 1 for i in range(6)) == 3, e.w('snailt') > 0, e.b('lives') == l+1, e.w('score') >= s+250][t], t; same(e, t)
print('alles ok')
