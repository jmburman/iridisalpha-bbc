"""Build the loading screen: assets/boxart.png as a MODE 1 screen (320 x 256,
four colours: black and the three of the BBC's eight that suit the picture
best, found by trying them all, Floyd-Steinberg dithered).

  python3 tools/make_loading.py assets/boxart.png build/loading.bin build/loading_pal.txt [preview.png]

loading_pal.txt: the VDU 19 commands that give logical colours 1-3 their
colours. The picture uses red, blue and white: !BOOT (tools/make_sprites.py)
changes logical 2 (yellow by default) to blue to match.
"""
import itertools, sys
from PIL import Image, ImageDraw, ImageFont, ImageFilter

BBC = [(0,0,0),(255,0,0),(0,255,0),(255,255,0),(0,0,255),(255,0,255),(0,255,255),(255,255,255)]
H = 256
W = 193

BAYER = [[0, 8, 2, 10], [12, 4, 14, 6], [3, 11, 1, 9], [15, 7, 13, 5]]
SPREAD = 90

def dither(im, cols, spread=None):
    spread = SPREAD if spread is None else spread
    w, h = im.size
    out = [[0] * w for _ in range(h)]
    for y in range(h):
        for x in range(w):
            p = im.getpixel((x, y))
            t = (BAYER[y & 3][x & 3] - 7.5) / 16 * spread
            q = [p[c] + t for c in range(3)]
            out[y][x] = min(range(4), key=lambda k: sum((q[c] - cols[k][c]) ** 2 for c in range(3)))
    return out

def dither_fs(im, cols):
    w, h = im.size
    px = [[list(im.getpixel((x, y))) for x in range(w)] for y in range(h)]
    out = [[0] * w for _ in range(h)]
    for y in range(h):
        for x in range(w):
            old = px[y][x]
            i = min(range(4), key=lambda k: sum((old[c] - cols[k][c]) ** 2 for c in range(3)))
            out[y][x] = i
            e = [old[c] - cols[i][c] for c in range(3)]
            for dx, dy, wt in ((1, 0, 7), (-1, 1, 3), (0, 1, 5), (1, 1, 1)):
                xx, yy = x + dx, y + dy
                if 0 <= xx < w and yy < h:
                    for c in range(3):
                        px[yy][xx][c] += e[c] * wt / 16
    return out

LOGO_W, LOGO_H = 250, 81
LOGO_SPREAD = 28

def main():
    src, out, pal = sys.argv[1:4]
    combo = tuple(int(c) for c in (sys.argv[5] if len(sys.argv) > 5 else '1,3,4').split(','))
    cols = [BBC[0]] + [BBC[i] for i in combo]
    # the art: the box art below the title area
    art = Image.open(src).convert('RGB')
    art = art.crop((30, 262, art.width - 30, 860))   # sides trimmed, nothing below the legs
    ah = H - LOGO_H - 1
    aw = 320   # stretched to the full width
    art = art.resize((aw, ah), Image.LANCZOS)
    art = art.point([int(255 * (i / 255) ** 1.15) for i in range(256)] * 3)
    logo = Image.open('assets/logo_c64.png').convert('RGB').resize((LOGO_W, LOGO_H), Image.LANCZOS)
    g_art = dither(art, cols)
    low = logo.crop((0, 58, LOGO_W, LOGO_H)).point([min(255, int(i * 2.2)) for i in range(256)] * 3)
    logo.paste(low, (0, 58))
    logo = logo.point([0 if i < 60 else i for i in range(256)] * 3)
    logo = logo.filter(ImageFilter.UnsharpMask(1.2, 160, 2))
    g_logo = dither(logo, cols, LOGO_SPREAD)
    # the C64 logo's ALPHA is a faint strip that does not survive the
    # shrink, so it is drawn again: crisp yellow capitals, no dither
    for y in range(62, LOGO_H):
        for x in range(LOGO_W):
            g_logo[y][x] = 0
    big = Image.new('L', (LOGO_W * 4, 17 * 4), 0)
    d = ImageDraw.Draw(big)
    f = ImageFont.truetype('/usr/share/fonts/truetype/freefont/FreeSansBoldOblique.ttf', 17 * 4 - 8)
    word = 'ALPHA'
    gap = 22
    ws = [d.textlength(c, font=f) for c in word]
    x0 = (LOGO_W * 4 - (sum(ws) + gap * 4)) / 2
    for c, w in zip(word, ws):
        d.text((x0, -6), c, font=f, fill=255, stroke_width=1, stroke_fill=255)
        x0 += w + gap
    small = big.resize((LOGO_W, 17), Image.LANCZOS)
    for y in range(17):
        for x in range(LOGO_W):
            if small.getpixel((x, y)) > 110 and 63 + y < LOGO_H:
                g_logo[63 + y][x] = 2
    grid = [[0] * 320 for _ in range(256)]
    for y in range(LOGO_H):
        for x in range(LOGO_W):
            grid[y][(320 - LOGO_W) // 2 + x] = g_logo[y][x]
    for y in range(ah):
        for x in range(aw):
            grid[LOGO_H + 1 + y][(320 - aw) // 2 + x] = g_art[y][x]
    data = bytearray(0x5000)
    for y in range(256):
        for x in range(320):
            c = grid[y][x]
            a = (y >> 3) * 640 + (x >> 2) * 8 + (y & 7)
            p = x & 3
            if c & 2: data[a] |= 0x80 >> p
            if c & 1: data[a] |= 0x08 >> p
    open(out, 'wb').write(data)
    open(pal, 'w').write(''.join('VDU19,%d,%d;0;0;:' % (i + 1, combo[i]) for i in range(3)))
    if len(sys.argv) > 4 and sys.argv[4] != '-':
        pv = Image.new('RGB', (320, 256))
        pv.putdata([cols[grid[y][x]] for y in range(256) for x in range(320)])
        pv.resize((960, 768), Image.NEAREST).save(sys.argv[4])
    print('colours', combo)

main()
