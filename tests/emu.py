"""Laesst kullerb.nasm in einem 8086-Emulator (unicorn) laufen und zeichnet die
GEOS-Aufrufe nach. Aus Kugeldrache 1.0 uebernommen."""
import re
from unicorn import *
from unicorn.x86_const import *
from PIL import Image, ImageDraw, ImageFont
CS, DS, SS, HEAP = 0x1000, 0x3000, 0x2000, 0x5000
PAL = [(0,0,0),(0,0,170),(0,170,0),(0,170,170),(170,0,0),(170,0,170),(170,85,0),(170,170,170),
       (85,85,85),(85,85,255),(85,255,85),(85,255,255),(255,85,85),(255,85,255),(255,255,85),(255,255,255)]
R = {n: globals()['UC_X86_REG_' + n.upper()] for n in
     ('ax', 'bx', 'cx', 'dx', 'si', 'di', 'bp', 'sp', 'ds', 'es', 'cs', 'ss', 'eflags')}
# 8086-Emulator-Umgebung fuer die Tests: laedt das Programm, bildet die
# Kernelaufrufe nach und erlaubt, Variablen zu lesen und zu setzen.
class Emu:
    def __init__(self, binfile, mapfile, vw=630, vh=417, watch=True):
        self.vw, self.vh = vw, vh
        self.sym = {}
        for line in open(mapfile):
            m = re.match(r'\s+([0-9A-F]+)\s+([0-9A-F]+)\s+(\S+)$', line)
            if m: self.sym[m.group(3)] = int(m.group(1), 16)
        code = open(binfile, 'rb').read()[:self.sym['var_end']]
        self.blk = 9216+6+18432+2400+2100*4
        mu = self.mu = Uc(UC_ARCH_X86, UC_MODE_16)
        mu.mem_map(0, 0x80000); mu.mem_write(0, b'\xcb' * 0x200); mu.mem_write(CS * 16, code)
        self.calls, self.files, self.wild, self.msgs = [], {}, [], []
        self.fonts = {}; self.texts = []; self.area = self.text = 0; self.font = None
        self.posted = 0; self.slept = 0; self.fh = None; self.ndraw = 0; self.insn = 0
        self.newimg()
        mu.hook_add(UC_HOOK_INSN, lambda uc, port, size, v, ud: None, None, 1, 0, UC_X86_INS_OUT)
        mu.hook_add(UC_HOOK_INSN, lambda uc, port, size, ud: 0, None, 1, 0, UC_X86_INS_IN)
        mu.hook_add(UC_HOOK_CODE, self.kernel, begin=0, end=0x1ff)
        lo, hi = CS * 16 + self.sym['var_start'], CS * 16 + self.sym['var_end']
        def wr(uc, acc, addr, size, val, ud):
            ok = (SS * 16 + 0xE000 <= addr < SS * 16 + 0x10000 or DS * 16 + 0xAE <= addr < DS * 16 + 0xD0
                  or lo <= addr < hi or HEAP * 16 <= addr and addr + size <= HEAP * 16 + self.blk)
            if not ok: self.wild.append((hex(uc.reg_read(UC_X86_REG_IP)), hex(addr)))
        if watch: mu.hook_add(UC_HOOK_MEM_WRITE, wr)
        mu.mem_write(DS * 16 + 0xAE, b'\0\0')
    def newimg(self): self.img = Image.new('RGB', (self.vw, self.vh), 'white'); self.d = ImageDraw.Draw(self.img)
    def bios(self): self.mu.mem_write(0x46c, (int(self.slept * 18.2 / 60) & 0xffff).to_bytes(2, 'little'))
    def fnt(self, n):
        if n not in self.fonts: self.fonts[n] = ImageFont.truetype('DejaVuSans.ttf', round(n * .9))
        return self.fonts[n]
    def g(self, r): return self.mu.reg_read(R[r])
    def s(self, r, v): self.mu.reg_write(R[r], v)
    def cf(self, v): self.s('eflags', self.g('eflags') & ~1 | v)
    def b(self, n, o=0): return self.mu.mem_read(CS * 16 + self.sym[n] + o, 1)[0]
    def w(self, n, o=0): return int.from_bytes(self.mu.mem_read(CS * 16 + self.sym[n] + o, 2), 'little')
    def sw(self, n, o=0): v = self.w(n, o); return v - 65536 if v > 32767 else v
    def ww(self, n, v, o=0): self.mu.mem_write(CS * 16 + self.sym[n] + o, (v & 0xffff).to_bytes(2, 'little'))
    def wb(self, n, v, o=0): self.mu.mem_write(CS * 16 + self.sym[n] + o, bytes([v]))
    def arr(self, n, k): return bytes(self.mu.mem_read(CS * 16 + self.sym[n], k))
    def zstr(self, seg, off): return bytes(self.mu.mem_read(seg * 16 + off, 40)).split(b'\0')[0].decode()
    def kernel(self, uc, n, size, ud):
        g = self.g; self.calls.append(n); s16 = lambda v: v - 65536 if v > 32767 else v
        if n == 0:
            assert g('ax') == self.blk, g('ax'); self.s('ax', HEAP); self.s('bx', 0x77); self.cf(0)
        elif n == 150: self.s('bx', 0x100 + g('bx'))
        elif n == 169:
            if g('ax') == 0x2063: self.s('bp', 0x55)
            elif g('ax') == 0x0c30: self.posted += 1
            else: self.msgs.append((g('ax'), g('si')))
        elif n == 184: self.slept += g('ax'); self.bios()
        elif n == 440: self.s('ax', 0); self.s('bx', 0); self.s('cx', self.vw - 1); self.s('dx', self.vh - 1)
        elif n == 355: self.area = g('ax') & 255
        elif n == 359: self.text = g('ax') & 255
        elif n == 366: self.font = g('dx')
        elif n == 336:
            assert g('di') == 0x55; x0, y0, x1, y1 = map(s16, (g('ax'), g('bx'), g('cx'), g('dx')))
            if x1 >= x0 and y1 >= y0: self.d.rectangle([x0, y0, x1, y1]   # einschliesslich, wie GeoWorks 1.28
               , fill=PAL[self.area])
        elif n == 330:
            assert g('di') == 0x55; raw = bytes(uc.mem_read(g('ds') * 16 + g('si'), g('cx')))
            x = s16(g('ax')); x0 = x; k = self.font // 12
            for ch, c in zip(raw.decode('mac_roman'), raw):
                self.d.text((x, g('bx')), ch, fill=PAL[self.text], font=self.fnt(self.font)); x += self.b('bw12', c - 32) * k
            self.texts.append((x0, g('bx'), x, raw.decode('mac_roman')))
        elif n == 326:
            assert g('di') == 0x55; self.ndraw += 1; p = g('ds') * 16 + g('si')
            w, h = (int.from_bytes(uc.mem_read(p + i, 2), 'little') for i in (0, 2))
            assert bytes(uc.mem_read(p + 4, 2)) == b'\0\1' and w % 2 == 0 and 0 < w <= 192 and 0 < h <= 192, (w, h)
            px = bytearray()
            for v in bytes(uc.mem_read(p + 6, w // 2 * h)): px += bytes(PAL[v >> 4]) + bytes(PAL[v & 15])
            self.img.paste(Image.frombytes('RGB', (w, h), bytes(px)), (s16(g('ax')), s16(g('bx'))))
        elif n in (52, 53):
            self.fh = self.zstr(g('ds'), g('dx'))
            if n == 53: self.files[self.fh] = b''
            self.cf(0 if self.fh in self.files else 1); self.s('ax', 5)
        elif n == 58: uc.mem_write(g('ds') * 16 + g('dx'), self.files[self.fh][:g('cx')]); self.cf(0)
        elif n == 59: self.files[self.fh] = bytes(uc.mem_read(g('ds') * 16 + g('dx'), g('cx'))); self.cf(0)
    def call(self, name, far=True, **regs):
        mu = self.mu
        for r, v in (('cs', CS), ('ss', SS), ('ds', DS), ('es', DS), ('sp', 0xFF00)): self.s(r, v)
        mu.mem_write(SS * 16 + 0xFF00, (0xFFF0).to_bytes(2, 'little') + CS.to_bytes(2, 'little'))
        for r, v in regs.items(): self.s(r, v)
        mu.emu_start(CS * 16 + self.sym[name], CS * 16 + 0xFFF0, count=90_000_000)
        assert self.g('sp') == 0xFF00 + (4 if far else 2), name + ': Stapel'
        assert not self.wild, self.wild[:5]
    def draw(self): self.call('vis_draw', bp=0x55)
    def tick(self, n=1):
        for _ in range(n): self.call('tick')
    def step(self, n=1):
        c = self.w('clk'); lim = 0
        while (self.w('clk') - c) & 0xffff < n:
            self.tick(); lim += 1; assert lim < 20*n+50
    def key(self, cl, ch=0, up=False): self.call('vis_kbd_char', cx=ch << 8 | cl, dx=1 if up else 4)
    def click(self, x, y): self.call('vis_start_select', cx=x, dx=y)
    def mouse(self, x, y=100): self.call('vis_ptr', cx=x, dx=y)
