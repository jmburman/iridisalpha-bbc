"""Build the title screen (and loading screen) and the title music's
pitches from the C64 source.

  python3 tools/make_title.py build/title.bin build/title_data.asm

title.bin: a MODE 1 screen from &3000, C64 rows 0-20 drawn on MODE 1 rows
3-23 (as bbc/src/flow.asm: txt_pos places text): the C64's title stripes
(rows 2-8, character $00), the big IRIDIS letters and ALPHA (sprites, as
UpdateTitleTextSprites places them: x-expanded and y-expanded,
multicolour) and the five text lines (DrawTitleScreenText), with lines 3-5
changed for the BBC's keys. MODE 1 has four colours: 1 is the stripes and
2 the letters (both cycled by the title screen), 3 white.

title_data.asm: title_per_lo / title_per_hi, the SN76489 period (as the
two bytes the chip wants) for each of the C64's 60 title music notes
(titleMusicLowBytes / titleMusicHiBytes).
"""
import os, re, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import c64mem

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..')
SRC = os.path.join(ROOT, 'c64', 'src')
GFX = os.path.join(SRC, 'graphics')
ROWS = 24                       # MODE 1 rows saved in TITLE (the rest is blank)
ROWS2 = 32                      # and in TITLE2, which has the credits below
ROW_OFFSET = 3

LINES = [
    "IRIDIS ALPHA.....  HARD AND FAST ZAPPING",
    "PRESS RETURN TO BEGIN PLAY.. THE KEYS:  ",
    "Z/X LEFT/RIGHT  : OR , UP  / DOWN       ",
    "RETURN FIRE...CREATED BY JEFF MINTER    ",
    "LAST GILBY HIT 0000000;                 ",
]

CREDITS = [
    "BBC MASTER 128 PORT BY A SUPER         ",
    "INTELLIGENCE KNOWN AS CLAUDE, WITH MINOR",
    "GUIDANCE FROM A MERE MORTAL CALLED     ",
    "JOOLS THE OBSCURE!                     ",
]

def main():
    out_bin, out_asm = sys.argv[1:3]
    mem, _ = c64mem.load([os.path.join(GFX, 'charset.asm'), os.path.join(GFX, 'sprites.asm')])
    # C64 hi-res pixel colours (MODE 1 logical) on a 320 x 256 canvas
    px = [[0] * 320 for _ in range(256)]
    def glyph(ch, col, row, colour):
        for y in range(8):
            bits = mem[(ch & 0x3F) * 8 + y]
            for x in range(8):
                if bits & (0x80 >> x):
                    px[(row + ROW_OFFSET) * 8 + y][col * 8 + x] = colour
    for row in range(2, 9):
        for col in range(40):
            glyph(0, col, row, 1)
    for i, text in enumerate(LINES):
        assert len(text) == 40, (len(text), text)
        for col, ch in enumerate(text):
            glyph(ord(ch), col, 11 + 2 * i + 1, 3)
    for i, text in enumerate(CREDITS):
        text = text.ljust(40)
        assert len(text) == 40, text
        for col, ch in enumerate(text):
            glyph(ord(ch), col, 22 + 2 * i, 3)
    def sprite(ptr, sx, sy, multi, expand, colours):
        base = ptr * 64 - 0x2000
        for line in range(21):
            bits = (mem[base + line * 3] << 16) | (mem[base + line * 3 + 1] << 8) | mem[base + line * 3 + 2]
            for p in range(24):
                if multi:
                    pair = (bits >> (22 - 2 * (p // 2))) & 3
                    c = colours[pair]
                else:
                    c = colours[1] if bits & (1 << (23 - p)) else None
                if c is None:
                    continue
                for dy in range(2 if expand else 1):
                    for dx in range(2 if expand else 1):
                        x = sx - 24 + p * (2 if expand else 1) + dx
                        y = sy - 50 + line * (2 if expand else 1) + dy + ROW_OFFSET * 8
                        if 0 <= x < 320 and 0 <= y < 256:
                            px[y][x] = c
    # letters: own colour (10) -> 2, $D025 grey (01) -> 3, $D026 black (11) -> 0
    letters = [(0xF1, 0x20), (0xF2, 0x50), (0xF1, 0x80), (0xF3, 0xB0), (0xF1, 0xE0), (0xF4, 0x110)]
    for ptr, x in letters:
        sprite(ptr, x, 0x40, True, True, {0: None, 1: 3, 2: 2, 3: 0})
    sprite(0xF5, 0xFF, 0x70, False, False, {1: 3})
    # MODE 1 bytes: 4 pixels a byte, bit 7-4 = colour bit 1... (pixel p: bits 7-p and 3-p)
    data = bytearray(ROWS * 640)
    for row in range(ROWS):
        for col in range(80):
            for y in range(8):
                b = 0
                for p in range(4):
                    c = px[row * 8 + y][col * 4 + p]
                    if c & 2:
                        b |= 0x80 >> p
                    if c & 1:
                        b |= 0x08 >> p
                data[row * 640 + col * 8 + y] = b
    open(out_bin, 'wb').write(data)

    # The title screen proper (TITLE2): rows 0-11 (lines 0-95: the stripes
    # and the letters) in MODE 2's 16 colours, which title.asm switches to
    # for them, then rows 12-23 as above in MODE 1 (the alpha, moved down
    # to start at line 96, and the text). Logical colours in the top part:
    # 0 black, 1 red, 2 yellow, 3 green, 4 cyan, 5 magenta, 6 blue, 8-13
    # the six letters (their colours cycle), 14 white.
    LOGO_ROWS = 12
    p2 = [[0] * 320 for _ in range(256)]
    stripe_colours = [1, 0, 2, 3, 4, 5, 6]         # 0: orange, alternate red/yellow
    for r, c64row in enumerate(range(2, 9)):
        for y in range(8):
            if not (mem[y] & 1):
                continue
            if r == 6 and y >= 5:
                continue            # a black band between the stripes and the alpha,
                                    # where title.asm switches modes
            c = stripe_colours[r] or (1 if y % 2 == 0 else 2)
            for x in range(320):
                p2[(c64row + ROW_OFFSET) * 8 + y][x] = c
    def sprite2(canvas, ptr, sx, sy, multi, expand, colours, dy0=0):
        base = ptr * 64 - 0x2000
        for line in range(21):
            bits = (mem[base + line * 3] << 16) | (mem[base + line * 3 + 1] << 8) | mem[base + line * 3 + 2]
            for q in range(24):
                if multi:
                    c = colours[(bits >> (22 - 2 * (q // 2))) & 3]
                else:
                    c = colours[1] if bits & (1 << (23 - q)) else None
                if c is None:
                    continue
                for dy in range(2 if expand else 1):
                    for dx in range(2 if expand else 1):
                        x = sx - 24 + q * (2 if expand else 1) + dx
                        y = sy - 50 + line * (2 if expand else 1) + dy + ROW_OFFSET * 8 + dy0
                        if 0 <= x < 320 and 0 <= y < 256:
                            canvas[y][x] = c
    for k, (ptr, x) in enumerate(letters):
        sprite2(p2, ptr, x, 0x40, True, True, {0: None, 1: 14, 2: 8 + k, 3: 0})
    # the alpha, 12 lines lower, in the MODE 1 part (white = 3)
    p1 = [[0] * 320 for _ in range(256)]
    sprite2(p1, 0xF5, 0xFF, 0x70, False, False, {1: 3}, dy0=12)
    for y in range(LOGO_ROWS * 8, 256):
        for x in range(320):
            if px[y][x] == 3:
                p1[y][x] = 3
    data2 = bytearray(ROWS2 * 640)
    for row in range(ROWS2):
        for col in range(80):
            for y in range(8):
                b = 0
                if row < LOGO_ROWS:
                    # MODE 2: two pixels a byte (160 wide); pixel p: bits 7-p, 5-p, 3-p, 1-p
                    for q in range(2):
                        c = p2[row * 8 + y][(col * 2 + q) * 2]
                        for bit in range(4):
                            if c & (8 >> bit):
                                b |= 0x80 >> (q + 2 * bit)
                else:
                    for q in range(4):
                        c = p1[row * 8 + y][col * 4 + q]
                        if c & 2:
                            b |= 0x80 >> q
                        if c & 1:
                            b |= 0x08 >> q
                data2[row * 640 + col * 8 + y] = b
    open(out_bin.replace('title.bin', 'title2.bin'), 'wb').write(data2)

    src = open(os.path.join(SRC, 'iridisalpha.asm'), encoding='latin-1').read()
    def table(name):
        a = src.index(name + ' ')
        block = src[a:src.index('\n\n', a)]
        return [int(v, 16) for v in re.findall(r'\$([0-9A-Fa-f]{2})', block)]
    hi, lo = table('titleMusicHiBytes'), table('titleMusicLowBytes')
    assert len(hi) == len(lo) == 60
    per_lo, per_hi = [], []
    for h, l in zip(hi, lo):
        hz = ((h << 8) | l) * 985248 / 16777216
        n = min(1023, max(1, round(4000000 / 32 / hz)))
        per_lo.append(n & 15)
        per_hi.append(n >> 4)
    lines = ['\\ Generated by tools/make_title.py - do not edit.', '', '.title_per_lo']
    for i in range(0, 60, 12):
        lines.append('    EQUB ' + ', '.join('%d' % v for v in per_lo[i:i + 12]))
    lines.append('.title_per_hi')
    for i in range(0, 60, 12):
        lines.append('    EQUB ' + ', '.join('%d' % v for v in per_hi[i:i + 12]))
    open(out_asm, 'w').write('\n'.join(lines) + '\n')

if __name__ == '__main__':
    main()
